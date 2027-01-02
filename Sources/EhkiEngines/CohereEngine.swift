#if os(macOS)
import EhkiCore
import Foundation

public struct HeardPiece: Equatable, Sendable {
    public let start: Double
    public let end: Double
    public let text: String
    public let isCertain: Bool
    public let isComplete: Bool

    public init(start: Double, end: Double, text: String, isCertain: Bool = true, isComplete: Bool = true) {
        self.start = start
        self.end = end
        self.text = text
        self.isCertain = isCertain
        self.isComplete = isComplete
    }
}

public struct CohereEngine: Sendable {
    struct Answer: Equatable {
        let text: String
        let isCertain: Bool
        let isComplete: Bool
    }

    private static let shortPiece = Audio.sampleRate * 3
    private static let failuresInARow = 3

    public let helper: ListenerHelper
    public let voiceCheck: VoiceCheck

    public init(helper: ListenerHelper, cutter: SpeechCutter = SpeechCutter()) {
        self.helper = helper
        voiceCheck = VoiceCheck(helper: helper, cutter: cutter)
    }

    public func pieces(of source: some AudioSource, after time: Double = 0) -> AsyncThrowingStream<HeardPiece, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await helper.keepRunning {
                        try await listen(to: source, after: Int((time * Double(Audio.sampleRate)).rounded())) { continuation.yield($0) }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func listen(to source: some AudioSource, after first: Int, found: @Sendable (HeardPiece) -> Void) async throws {
        var failures = 0
        for range in try await voiceCheck.pieces(of: source) where range.upperBound > first {
            try Task.checkCancellation()
            let heard = try await hear(range, of: source)
            failures = heard == nil ? failures + 1 : 0
            guard failures < Self.failuresInARow else { throw EngineError.serverStopped }
            let piece = heard ?? Self.piece(range, Answer(text: "", isCertain: false, isComplete: false))
            if !piece.text.isEmpty || !piece.isComplete { found(piece) }
        }
    }

    public func hear(_ range: Range<Int>, of source: some AudioSource) async throws -> HeardPiece? {
        try await hear(source.samples(in: range)).map { Self.piece(range, $0) }
    }

    private static func piece(_ range: Range<Int>, _ answer: Answer) -> HeardPiece {
        HeardPiece(
            start: Double(range.lowerBound) / Double(Audio.sampleRate), end: Double(range.upperBound) / Double(Audio.sampleRate),
            text: answer.text, isCertain: answer.isCertain, isComplete: answer.isComplete
        )
    }

    private func hear(_ samples: [Float]) async throws -> Answer? {
        guard let free = try await hear(samples, as: .automatic) else { return nil }
        guard samples.count < Self.shortPiece else {
            return Answer(text: Self.withoutOtherAlphabets(free.text), isCertain: free.isComplete, isComplete: free.isComplete)
        }
        guard let arabic = try await hear(samples, as: .arabic) else { return nil }
        return Self.choose(free: free, arabic: arabic)
    }

    private func hear(_ samples: [Float], as language: SpokenLanguage) async throws -> ListenerHelper.Heard? {
        for _ in 0..<2 {
            do {
                return try await helper.hear(samples, language: language)
            } catch let error as EngineError where error == .serverStopped || error == .badAnswer {
                continue
            }
        }
        return nil
    }

    static func choose(free: ListenerHelper.Heard, arabic: ListenerHelper.Heard) -> Answer {
        let words = (free: plain(free.text), arabic: plain(arabic.text))
        if free.isComplete, commonEnglish.contains(words.free) {
            return Answer(text: free.text, isCertain: true, isComplete: true)
        }
        return Answer(
            text: withoutOtherAlphabets(arabic.text), isCertain: arabic.isComplete && words.free == words.arabic, isComplete: arabic.isComplete
        )
    }

    private static let commonEnglish: Set<String> = [
        "okay", "ok", "yes", "no", "bye", "bye bye", "thanks", "thank you", "you re welcome", "sorry", "hi", "hello",
    ]

    private static func plain(_ text: String) -> String {
        text.lowercased().decomposedStringWithCanonicalMapping
            .filter { !$0.isWhitespace || $0 == " " }.unicodeScalars.filter { !$0.properties.isDiacritic && $0.properties.generalCategory != .nonspacingMark }
            .reduce(into: "") { $0.unicodeScalars.append($1) }
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    static func withoutOtherAlphabets(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).filter { word in
            word.unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || isArabicOrLatin($0) }
        }
        .joined(separator: " ")
    }

    private static func isArabicOrLatin(_ letter: Unicode.Scalar) -> Bool {
        switch letter.value {
        case 0x41...0x24F, 0x300...0x36F, 0x600...0x6FF, 0x750...0x77F, 0x1E00...0x1EFF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: true
        default: false
        }
    }
}
#endif
