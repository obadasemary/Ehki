#if DEBUG
import EhkiCore
import EhkiTranslation
import Foundation

actor DemoTranslation: BrowserTranslationService, KeyTranslationService, ProgramTranslationService {
    private var name: String?
    private let problem: (any Error)?
    private let isConfirmed: Bool
    private let answers: String
    private let modelName: String
    private(set) var texts: [String] = []
    private(set) var usedModels: [String] = []
    private(set) var accountReads = 0

    init(
        name: String? = nil, answers: String = "someone@example.com", modelName: String = "GPT Example", problem: (any Error)? = nil,
        isConfirmed: Bool = true
    ) {
        self.answers = answers
        self.modelName = modelName
        self.name = name
        self.problem = problem
        self.isConfirmed = isConfirmed
    }

    func account() -> String? {
        accountReads += 1
        return name
    }

    func connect(asAnother _: Bool, page _: CallbackPage, open _: @escaping @Sendable (URL) async -> Void) async throws -> String {
        try connect()
    }

    func connect(key _: String) throws -> String { try connect() }

    func connect() throws -> String {
        if let problem { throw problem }
        name = answers
        return answers
    }

    func disconnect() -> Bool {
        name = nil
        return isConfirmed
    }

    func prepare() {}

    func models() -> [TranslationModel] {
        [TranslationModel(id: "first", name: modelName, efforts: [.low, .medium, .high, .xhigh]),
         TranslationModel(id: "second", name: modelName + " Small")]
    }

    func translate(_ text: String, with model: TranslationModel) throws -> String {
        texts.append(text)
        usedModels.append(model.id)
        if let problem { throw problem }
        return "In English"
    }
}
#endif
