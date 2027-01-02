import EhkiCore

public protocol CohereListening: Sendable {
    func hear(_ samples: [Float], language: SpokenLanguage) async throws -> HeardSpeech
    func keepRunning<Result: Sendable>(_ work: @Sendable () async throws -> Result) async rethrows -> Result
}

extension CohereListening {
    public func write(_ samples: [Float], language: SpokenLanguage) async throws -> String {
        guard !samples.isEmpty else { return "" }
        return try await keepRunning {
            var parts: [String] = []
            for piece in SpeechPieces.of(samples) {
                try Task.checkCancellation()
                parts.append(try await writePiece(Array(piece), language))
            }
            return parts.filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    private func writePiece(_ samples: [Float], _ language: SpokenLanguage) async throws -> String {
        let first = try CohereText.checked(await hear(samples, language: language))
        guard CohereText.hasOtherAlphabets(first) else { return first }
        let second = try CohereText.checked(await hear(samples, language: .arabic))
        guard !CohereText.hasOtherAlphabets(second) else { throw EngineError.badAnswer }
        return second
    }
}
