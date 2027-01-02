import EhkiEngines
import Foundation

public protocol MeetingListener: Sendable {
    func voice(in sound: MeetingSound) async throws -> [Float]
    func hear(_ range: Range<Int>, of sound: MeetingSound) async throws -> HeardPiece?
}

public struct CohereListener: MeetingListener {
    private let engine: CohereEngine

    public init(helper: ListenerHelper, rules: MeetingRules = .trial) { engine = CohereEngine(helper: helper, cutter: rules.cutter) }
    public func voice(in sound: MeetingSound) async throws -> [Float] { try await engine.voiceCheck.probabilities(of: sound) }
    public func hear(_ range: Range<Int>, of sound: MeetingSound) async throws -> HeardPiece? { try await engine.hear(range, of: sound) }
}

public struct MeetingWriter: Sendable {
    private static let failuresInARow = 3
    private static let savesEvery = Duration.seconds(5)

    private let listener: any MeetingListener
    private let rules: MeetingRules

    public init(listener: any MeetingListener, rules: MeetingRules = .trial) {
        self.listener = listener
        self.rules = rules
    }

    public func write(
        _ meeting: Meeting, from files: MeetingFiles, clean: @Sendable (String) async -> String, waitForTurn: @Sendable () async throws -> Void,
        save: @Sendable (Meeting, _ part: Double) async throws -> Void
    ) async throws -> Meeting {
        var meeting = meeting
        if meeting.progress.written.isEmpty, meeting.progress.finished.isEmpty {
            meeting.length = files.length()
            meeting.lines = []
            meeting.marks = rules.marks(from: files.events(), length: meeting.length)
        }
        let mayEcho = meeting.usedHeadphones != true
        for (place, track) in Track.allCases.enumerated() where !meeting.progress.finished.contains(track.rawValue) {
            func part(_ share: Double) -> Double { (Double(place) + share) / Double(Track.allCases.count) }
            try await waitForTurn()
            let sound = track == .me && mayEcho ? try await files.withoutEcho(betweenParts: waitForTurn) : files.read(track)
            let count = try sound.sampleCount
            let chances = try await listener.voice(in: sound)
            let pieces = rules.pieces(from: chances, sampleCount: count)
            let first = Int(((meeting.progress.written[track.rawValue] ?? 0) * Sound.rate).rounded())
            var failures = 0
            var hasAnswered = false
            var saved = ContinuousClock.now
            for piece in pieces where piece.range.upperBound > first {
                try await waitForTurn()
                try Task.checkCancellation()
                let heard = try await listener.hear(piece.range, of: sound)
                failures = heard == nil ? failures + 1 : 0
                hasAnswered = hasAnswered || heard != nil
                guard failures < Self.failuresInARow else { throw EngineError.serverStopped }
                let (start, end) = (Double(piece.range.lowerBound) / Sound.rate, Double(piece.range.upperBound) / Sound.rate)
                let text = await clean(heard?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if let heard, !text.isEmpty, !CohereDictation.isStuck(text) {
                    meeting.lines.append(Meeting.Line(
                        id: 0, track: track, start: start, end: end, text: text, isUnsure: piece.isUnsure || !heard.isCertain || !heard.isComplete
                    ))
                } else if heard == nil || !text.isEmpty || end - start >= rules.shortestEmptyPiece {
                    meeting.marks.append(Meeting.Mark(.notWritten, track: track, start: start, end: end))
                }
                meeting.progress.written[track.rawValue] = end
                guard ContinuousClock.now - saved > Self.savesEvery else { continue }
                saved = .now
                meeting.putInOrder()
                try await save(meeting, part(end * Sound.rate / Double(max(1, count))))
            }
            guard failures == 0 || hasAnswered else { throw EngineError.serverStopped }
            let missed = try rules.notWritten(levels: Self.levels(of: sound), chances: chances, pieces: pieces)
            meeting.marks += missed.map { Meeting.Mark(.notWritten, track: track, start: $0.lowerBound, end: $0.upperBound) }
            meeting.progress.finished.insert(track.rawValue)
            meeting.putInOrder()
            try await save(meeting, part(1))
        }
        if mayEcho {
            try files.removeClean()
            meeting.lines = try RepeatedLines().remove(from: meeting.lines, me: files.read(.me), others: files.read(.others))
            meeting.putInOrder()
        }
        return meeting
    }

    static func levels(of sound: some AudioSource) throws -> [Float] {
        let count = try sound.sampleCount
        let step = SpeechCutter.frame * 1000
        return try stride(from: 0, to: count, by: step).flatMap { start in
            let samples = try sound.samples(in: start..<min(count, start + step))
            return stride(from: 0, to: samples.count, by: SpeechCutter.frame).map { at in
                Sound.decibels(Sound.rms(samples[at..<min(samples.count, at + SpeechCutter.frame)]))
            }
        }
    }
}

extension Meeting {
    mutating func putInOrder() {
        lines.sort { ($0.start, $0.track.rawValue) < ($1.start, $1.track.rawValue) }
        for index in lines.indices { lines[index].id = index + 1 }
        marks.sort { $0.start < $1.start }
    }
}
