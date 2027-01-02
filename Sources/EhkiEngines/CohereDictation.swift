#if os(macOS)
import EhkiCore

public struct CohereDictation: SpeechEngine {
    public let helper: ListenerHelper

    public init(helper: ListenerHelper) {
        self.helper = helper
    }

    public func prepare() async throws {
        try await helper.prepare()
    }

    public func transcribe(_ samples: [Float], language: SpokenLanguage) async throws -> String {
        try await helper.write(samples, language: language)
    }
}
#endif
