public enum Listener: String, CaseIterable, Codable, Sendable {
    case tinyASR
    case qwenCleo
    case cohere
}

public enum SpokenLanguage: String, CaseIterable, Codable, Sendable {
    case automatic
    case arabic
    case english
}

public protocol SpeechEngine: Sendable {
    func prepare() async throws
    func transcribe(_ samples: [Float], language: SpokenLanguage) async throws -> String
}

public enum Audio {
    public static let sampleRate = 16_000
}
