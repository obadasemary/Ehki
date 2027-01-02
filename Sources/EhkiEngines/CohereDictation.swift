#if os(macOS)
import EhkiCore
import Foundation

public struct CohereDictation: SpeechEngine {
    private static let longestPhrase = 8
    private static let mostRepeats = 8

    public let helper: ListenerHelper

    public init(helper: ListenerHelper) {
        self.helper = helper
    }

    public func prepare() async throws {
        try await helper.prepare()
    }

    public func transcribe(_ samples: [Float], language: SpokenLanguage) async throws -> String {
        guard !samples.isEmpty else { return "" }
        return try await helper.keepRunning {
            var parts: [String] = []
            for piece in QwenCleoEngine.pieces(of: samples) {
                try Task.checkCancellation()
                parts.append(try await hear(Array(piece), language))
            }
            return parts.filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    private func hear(_ samples: [Float], _ language: SpokenLanguage) async throws -> String {
        let first = try Self.checked(await helper.hear(samples, language: language))
        guard Self.hasOtherAlphabets(first) else { return first }
        let second = try Self.checked(await helper.hear(samples, language: .arabic))
        guard !Self.hasOtherAlphabets(second) else { throw EngineError.badAnswer }
        return second
    }

    static func checked(_ heard: ListenerHelper.Heard) throws -> String {
        guard heard.isComplete, !isStuck(heard.text) else { throw EngineError.badAnswer }
        return heard.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func hasOtherAlphabets(_ text: String) -> Bool {
        CohereEngine.withoutOtherAlphabets(text).count != text.split(whereSeparator: \.isWhitespace).joined(separator: " ").count
    }

    public static func isStuck(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        return (1...longestPhrase).contains { length in
            var same = 0
            for index in words.indices.dropFirst(length) {
                same = words[index] == words[index - length] ? same + 1 : 0
                if same >= length * (mostRepeats - 1) { return true }
            }
            return false
        }
    }
}
#endif
