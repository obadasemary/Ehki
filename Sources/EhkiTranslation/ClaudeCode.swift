import EhkiCore
import Foundation

public struct ClaudeCode: ProgramTranslationService {
    private struct Answer: Decodable {
        let is_error: Bool
        let result: String?
    }

    public static let usage = URL(string: "https://claude.ai/settings/usage")!
    public static let standardFolder = URL.temporaryDirectory.appending(path: "io.github.obadasemary.ehki/claude")
    private static let program = "claude"
    private static let efforts: [TranslationEffort] = [.low, .medium, .high, .xhigh, .max]
    private static let environment = [
        "CLAUDE_CODE_SKIP_PROMPT_HISTORY": "1", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC": "1", "DISABLE_AUTOUPDATER": "1",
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

    public func models() -> [TranslationModel] {
        ["haiku", "sonnet", "opus", "fable"].map { TranslationModel(id: $0, name: "Claude " + $0.capitalized, efforts: Self.efforts) }
    }

    public func translate(_ text: String, with model: TranslationModel) async throws -> String {
        guard let program = runner.find(Self.program) else { throw TranslationProblem.signedOut }
        let arguments = [
            "-p", "--model", model.id, "--system-prompt", TranslationRequest.instructions, "--tools", "", "--strict-mcp-config", "--safe-mode",
            "--disable-slash-commands", "--no-session-persistence", "--no-chrome", "--permission-mode", "dontAsk", "--permission-prompts", "none",
            "--output-format", "json",
        ] + (model.effort.map { ["--effort", $0.rawValue] } ?? [])
        let answer = try await run(program, arguments, input: ProgramText.question(text), limit: .seconds(120))
        guard let said = try? JSONDecoder().decode(Answer.self, from: answer.output) else { throw ProgramText.problem(answer) }
        guard answer.status == 0, !said.is_error, let english = said.result else { throw ProgramText.problem(said.result ?? "") }
        return ProgramText.answer(english)
    }

    private func run(_ program: URL, _ arguments: [String], input: String = "", limit: Duration = .seconds(30)) async throws -> ProgramAnswer {
        try await runner.run(ProgramCall(
            program: program, arguments: arguments, input: Data(input.utf8), folder: folder.empty("work"), environment: Self.environment, limit: limit
        )) { _ in }
    }

    private static func shown(_ program: URL) -> String { (program.path as NSString).abbreviatingWithTildeInPath }
}
