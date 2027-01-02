#if os(macOS)
import EhkiCore
import Foundation

public struct ClaudeCode: ProgramTranslationService, AnsweringService {
    private struct Answer: Decodable {
        let is_error: Bool
        let result: String?

        init?(_ output: Data) {
            let reader = JSONDecoder()
            guard let answer = (try? reader.decode(Self.self, from: output))
                ?? (try? reader.decode([Event].self, from: output))?.lazy.compactMap(\.answer).last
            else { return nil }
            self = answer
        }
    }

    private struct Event: Decodable {
        private enum CodingKeys: CodingKey { case type }

        let answer: Answer?

        init(from decoder: any Decoder) throws {
            let type = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .type)
            answer = type == "result" ? try Answer(from: decoder) : nil
        }
    }

    private struct ModelsAnswer: Decodable {
        struct Outer: Decodable { let response: Inner }
        struct Inner: Decodable { let models: [Model] }
        struct Model: Decodable {
            let value: String
            let displayName: String
            let supportedEffortLevels: [String]?
        }

        let response: Outer
    }

    public static let usage = URL(string: "https://claude.ai/settings/usage")!
    public static let standardFolder = URL.temporaryDirectory.appending(path: "com.SamuraiStudios.Ehki/claude")
    private static let program = "claude"
    private static let efforts: [TranslationEffort] = [.low, .medium, .high, .xhigh, .max]
    private static let environment = [
        "CLAUDE_CODE_SKIP_PROMPT_HISTORY": "1", hidesVersions: "1", "DISABLE_AUTOUPDATER": "1",
    ]

    private let runner: any ProgramRunner
    private let folder: ProgramFolder

    public init(runner: any ProgramRunner = InstalledPrograms(), folder: URL = Self.standardFolder) {
        self.runner = runner
        self.folder = ProgramFolder(root: folder)
    }

    public func extraTime(for _: String) -> Duration { ProgramText.extraTime }

    public func account() -> String? { runner.find(Self.program).map(Self.shown) }

    public func connect() async throws -> String {
        guard let program = runner.find(Self.program) else { throw SignInProblem.notInstalled }
        do {
            let answer = try await run(program, ["auth", "status"])
            guard answer.status == 0 else { throw SignInProblem.programSignedOut }
        } catch let problem as TranslationProblem {
            throw problem == .tooSlow ? SignInProblem.tookTooLong : .failed
        }
        return Self.shown(program)
    }

    public func disconnect() -> Bool {
        try? FileManager.default.removeItem(at: folder.root)
        return true
    }

    public func prepare() {}

    public func models() async throws -> [TranslationModel] {
        guard let program = runner.find(Self.program) else { throw TranslationProblem.signedOut }
        let answer = try await run(program, Self.askForModels, input: Self.modelsQuestion, environment: Self.environment.filter { $0.key != Self.hidesVersions })
        return Self.models(in: answer.output)
            ?? Self.latest.map { TranslationModel(id: $0, name: "Claude " + $0.capitalized, efforts: Self.efforts) }
    }

    private static let hidesVersions = "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"
    private static let latest = ["haiku", "sonnet", "opus", "fable"]
    private static let askForModels = [
        "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--tools", "", "--strict-mcp-config", "--safe-mode",
        "--no-session-persistence", "--no-chrome",
    ]
    private static let modelsQuestion = #"{"type":"control_request","request_id":"models","request":{"subtype":"initialize"}}"# + "\n"

    private static func models(in output: Data) -> [TranslationModel]? {
        let offered = output.split(separator: 0x0A).lazy.compactMap { try? JSONDecoder().decode(ModelsAnswer.self, from: $0) }.first?.response.response.models
        let named = (offered ?? []).filter { $0.value != "default" }.map { model in
            let levels = model.supportedEffortLevels ?? []
            return TranslationModel(
                id: model.value, name: "Claude " + model.displayName, efforts: TranslationEffort.allCases.filter { levels.contains($0.rawValue) }
            )
        }
        let first = latest.compactMap { id in named.first { $0.id == id } }
        return first.isEmpty ? nil : first + named.filter { !latest.contains($0.id) }
    }

    public func translate(_ text: String, with model: TranslationModel) async throws -> String {
        try await ask(TranslationRequest.instructions, ProgramText.question(text), model, limit: .seconds(120))
    }

    public var longestQuestion: Int { AIQuestion.longestOnline }

    public func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String {
        try await ask(question.instructions, ProgramText.safe(question.text), model, limit: .seconds(300))
    }

    private func ask(_ instructions: String, _ input: String, _ model: TranslationModel, limit: Duration) async throws -> String {
        guard let program = runner.find(Self.program) else { throw TranslationProblem.signedOut }
        let arguments = [
            "-p", "--model", model.id, "--system-prompt", instructions, "--tools", "", "--strict-mcp-config", "--safe-mode",
            "--disable-slash-commands", "--no-session-persistence", "--no-chrome", "--permission-mode", "dontAsk", "--permission-prompts", "none",
            "--output-format", "json",
        ] + (model.effort.map { ["--effort", $0.rawValue] } ?? [])
        let answer = try await run(program, arguments, input: input, limit: limit)
        guard let said = Answer(answer.output) else { throw ProgramText.problem(answer) }
        guard answer.status == 0, !said.is_error, let english = said.result else { throw ProgramText.problem(said.result ?? "") }
        return ProgramText.answer(english)
    }

    private func run(
        _ program: URL, _ arguments: [String], input: String = "", environment: [String: String] = Self.environment, limit: Duration = .seconds(30)
    ) async throws -> ProgramAnswer {
        try await runner.run(ProgramCall(
            program: program, arguments: arguments, input: Data(input.utf8), folder: folder.empty("work"), environment: environment, limit: limit
        )) { _ in }
    }

    private static func shown(_ program: URL) -> String { (program.path as NSString).abbreviatingWithTildeInPath }
}
#endif
