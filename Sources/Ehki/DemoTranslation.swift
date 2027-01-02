#if DEBUG
import EhkiCore
import EhkiTranslation
import Foundation

actor DemoTranslation: BrowserTranslationService, KeyTranslationService, ProgramTranslationService, DownloadedTranslationService, AnsweringService {
    private var name: String?
    private let answer: String
    private var problem: (any Error)?
    private let isConfirmed: Bool
    private let answers: String
    private let modelName: String
    nonisolated let longestQuestion = 24_000
    nonisolated let spaceNeeded = ModelPackage.gemma.bytes
    private let part: Double
    private let isStuck: Bool
    private var isOutdated: Bool
    private(set) var stops = 0
    private(set) var installs = 0
    private(set) var texts: [String] = []
    private(set) var questions: [AIQuestion] = []
    private(set) var usedModels: [String] = []
    private(set) var accountReads = 0

    init(
        name: String? = nil, answers: String = "someone@example.com", modelName: String = "GPT Example", problem: (any Error)? = nil,
        isConfirmed: Bool = true, part: Double = 0, isStuck: Bool = false, isOutdated: Bool = false, answer: String = #"{"points":[],"sentences":[]}"#
    ) {
        self.answer = answer
        self.part = part
        self.isStuck = isStuck
        self.isOutdated = isOutdated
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

    func fail(with problem: any Error) { self.problem = problem }
    func prepare() {}
    func stop() { stops += 1 }
    func downloadedPart() -> Double { part }

    func install(progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        installs += 1
        progress(part)
        if isStuck { try await Task.sleep(for: .seconds(600)) }
        return try connect()
    }

    func updatePart() -> Double? { isOutdated ? part : nil }

    func update(progress: @escaping @Sendable (Double) -> Void) async throws {
        progress(part)
        if isStuck { try await Task.sleep(for: .seconds(600)) }
        if let problem { throw problem }
        isOutdated = false
    }

    func models() -> [TranslationModel] {
        [TranslationModel(id: "first", name: modelName, efforts: [.low, .medium, .high, .xhigh]),
         TranslationModel(id: "second", name: modelName + " Small")]
    }

    func translate(_ text: String, with model: TranslationModel) async throws -> String {
        if isStuck { try await Task.sleep(for: .seconds(600)) }
        texts.append(text)
        usedModels.append(model.id)
        if let problem { throw problem }
        return "In English"
    }

    func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String {
        if isStuck { try await Task.sleep(for: .seconds(600)) }
        questions.append(question)
        usedModels.append(model.id)
        if let problem { throw problem }
        return answer
    }
}

actor DemoUpdater: ProgramUpdating {
    private var version: String
    private let newest: String?
    private let owner: ProgramOwner
    private let after: Result<String, ProgramUpdateProblem>
    private let isStuck: Bool
    private let tool: String
    private(set) var checks = 0
    private(set) var updates = 0

    init(
        _ version: String = "2.1.0", newest: String? = "2.2.0", owner: ProgramOwner = .itself, after: Result<String, ProgramUpdateProblem> = .success("2.2.0"),
        isStuck: Bool = false, tool: String = "claude"
    ) {
        self.tool = tool
        self.version = version
        self.newest = newest
        self.owner = owner
        self.after = after
        self.isStuck = isStuck
    }

    func installed() -> InstalledProgram { InstalledProgram(program: URL(filePath: "/fake/bin/claude"), version: ProgramVersion(version)!, owner: owner) }
    nonisolated func newestPage(for _: InstalledProgram) -> URL { URL(string: "https://nowhere.invalid/latest")! }

    func newest(for _: InstalledProgram) throws -> ProgramVersion {
        checks += 1
        guard let newest else { throw ProgramUpdateProblem.offline }
        return ProgramVersion(newest)!
    }

    nonisolated func command(for program: InstalledProgram) -> String? { [.claudeApp, .unknown].contains(program.owner) ? nil : tool + " update" }

    func update(_: InstalledProgram) async throws -> ProgramVersion {
        updates += 1
        if isStuck { try await Task.sleep(for: .seconds(600)) }
        version = try after.get()
        return ProgramVersion(version)!
    }
}
#endif
