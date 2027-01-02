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

public struct HeardSpeech: Equatable, Sendable {
    public let text: String
    public let isComplete: Bool

    public init(text: String, isComplete: Bool) {
        self.text = text
        self.isComplete = isComplete
    }
}

public protocol SpeechModeling: AnyObject {
    func warmUp()
    func hear(_ samples: [Float], language: SpokenLanguage, shouldStop: @escaping @Sendable () -> Bool) -> HeardSpeech?
}

public enum Audio {
    public static let sampleRate = 16_000

    public static func safe(_ sample: Float) -> Float {
        sample.isFinite ? max(-1, min(1, sample)) : 0
    }
}

public protocol LiveListening: Sendable {
    func begin(_ language: SpokenLanguage) async throws
    func push(_ samples: [Float])
    func finish() async throws -> String
    func drop() async
    func unload() async
}
