#if DEBUG
import EhkiCore
import EhkiTranslation
import Foundation

actor DemoTranslation: TranslationService {
    private var name: String?
    private let problem: (any Error)?
    private let isConfirmed: Bool
    private(set) var texts: [String] = []
    private(set) var usedModels: [String] = []
    private(set) var accountReads = 0

    init(name: String? = nil, problem: (any Error)? = nil, isConfirmed: Bool = true) {
        self.name = name
        self.problem = problem
        self.isConfirmed = isConfirmed
    }

    func account() -> String? {
        accountReads += 1
        return name
    }

    func connect(asAnother _: Bool, page _: CallbackPage, open _: @escaping @Sendable (URL) async -> Void) async throws -> String {
        if let problem { throw problem }
        name = "someone@example.com"
        return "someone@example.com"
    }

    func disconnect() -> Bool {
        name = nil
        return isConfirmed
    }

    func prepare() {}

    func models() -> [TranslationModel] {
        [TranslationModel(id: "first", name: "GPT Example", efforts: [.low, .medium, .high, .xhigh]), TranslationModel(id: "second", name: "GPT Example Small")]
    }

    func translate(_ text: String, with model: TranslationModel) throws -> String {
        texts.append(text)
        usedModels.append(model.id)
        if let problem { throw problem }
        return "In English"
    }
}
#endif
