import EhkiCore
import EhkiEngines
import Foundation

public struct MeetingRules: Equatable, Sendable {
    public struct Piece: Equatable, Sendable {
        public let range: Range<Int>
        public let isUnsure: Bool
    }

    public var longestPiece = 12.0
    public var shortestNotWritten = 3.0
    public var shortestEmptyPiece = 1.0
    public var shortestPauseInSound = 0.5
    public var quieterThanSpeech: Float = 12
    public var quietestSound: Float = -45
    public var shortestLoss = 1.5
    public var opening = 10.0
    public var mostAttempts = 3
    public var audioDays = 7
    public var cutter = SpeechCutter()

    public static let trial = MeetingRules()

    public init() {}

    public func pieces(from chances: [Float], sampleCount: Int) -> [Piece] {
        cutter.allPieces(from: chances, sampleCount: sampleCount).flatMap { split($0, chances) }.map { range in
            Piece(range: range, isUnsure: !cutter.isClearSpeech(in: range, chances))
        }
    }

    private func split(_ range: Range<Int>, _ chances: [Float]) -> [Range<Int>] {
        let longest = Int(longestPiece * Sound.rate)
        var parts: [Range<Int>] = []
        var start = range.lowerBound
        while range.upperBound - start > longest {
            let cut = quietest(from: start + longest / 2, to: start + longest, chances)
            parts.append(start..<cut)
            start = cut
        }
        return parts + [start..<range.upperBound]
    }

    private func quietest(from start: Int, to end: Int, _ chances: [Float]) -> Int {
        func chance(_ index: Int) -> Float {
            let first = min(chances.count, max(0, index - 3))
            return chances[first..<max(first, min(chances.count, index + 4))].reduce(0, +)
        }
        return ((start / SpeechCutter.frame + 1)..<(end / SpeechCutter.frame)).min { chance($0) < chance($1) }.map { $0 * SpeechCutter.frame } ?? end
    }

    public func notWritten(levels: [Float], chances: [Float], pieces: [Piece]) -> [Range<Double>] {
        let second = Sound.rate / Double(SpeechCutter.frame)
        let speech = zip(levels, chances).filter { $1 >= cutter.speech }.map(\.0).sorted()
        let floor = max(quietestSound, speech.isEmpty ? quietestSound : speech[speech.count / 2] - quieterThanSpeech)
        var isHeard = [Bool](repeating: false, count: levels.count)
        for piece in pieces {
            for index in (piece.range.lowerBound / SpeechCutter.frame..<piece.range.upperBound / SpeechCutter.frame + 1).clamped(to: isHeard.indices) {
                isHeard[index] = true
            }
        }
        var found: [Range<Int>] = []
        var start: Int?
        var last = 0
        func close() {
            if let first = start, Double(last + 1 - first) / second >= shortestNotWritten { found.append(first..<last + 1) }
            start = nil
        }
        for index in levels.indices {
            if isHeard[index] {
                close()
            } else if levels[index] >= floor {
                start = start ?? index
                last = index
            } else if start != nil, Double(index - last) / second > shortestPauseInSound {
                close()
            }
        }
        close()
        return found.map { Double($0.lowerBound) / second..<Double($0.upperBound) / second }
    }

    public func marks(from events: [CaptureEvent], length: Double) -> [Meeting.Mark] {
        var found: [Meeting.Mark] = []
        var open: [CaptureEvent.Kind: Double] = [:]
        var broken: [Track: Double] = [:]
        func close(_ kind: CaptureEvent.Kind, as mark: Meeting.Mark.Kind, _ track: Track, at end: Double) {
            guard let start = open.removeValue(forKey: kind), end > start else { return }
            found.append(Meeting.Mark(mark, track: track, start: start, end: end))
        }
        func recover(_ track: Track, at end: Double) {
            guard let start = broken.removeValue(forKey: track), end - start >= shortestLoss else { return }
            found.append(Meeting.Mark(.lost, track: track, start: start, end: end))
        }
        func closeAll(at end: Double) {
            close(.dictation, as: .dictation, .me, at: end)
            close(.cannotHear, as: .cannotHear, .others, at: end)
            for track in Track.allCases { recover(track, at: end) }
        }
        for event in events {
            switch event.kind {
            case .dictation: open[.dictation] = open[.dictation] ?? event.at
            case .dictated: close(.dictation, as: .dictation, .me, at: event.at)
            case .cannotHear: open[.cannotHear] = max(0, event.at - HearingWatch.limit)
            case .hearsAgain: close(.cannotHear, as: .cannotHear, .others, at: event.at)
            case .interrupted: if let track = event.track { broken[track] = broken[track] ?? event.at }
            case .recovered: if let track = event.track { recover(track, at: event.at) }
            case .gap:
                guard event.track == .me, let size = event.length, size >= shortestLoss, event.at + size > opening, broken[.me] == nil else { continue }
                let isKnown = found.contains { $0.kind == .lost && $0.track == .me && $0.start < event.at + size && $0.end > event.at - 1 }
                if !isKnown { found.append(Meeting.Mark(.lost, track: .me, start: event.at, end: event.at + size)) }
            case .paused:
                closeAll(at: event.at)
                open[.paused] = event.at
            case .resumed:
                open[.paused] = nil
                found.append(Meeting.Mark(.pause, start: event.at, end: event.at + (event.length ?? 0)))
            case .ended: closeAll(at: event.at)
            case .microphone, .refused, .dropped: continue
            }
        }
        closeAll(at: length)
        return found.sorted { $0.start < $1.start }
    }
}
