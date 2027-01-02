#if os(macOS)
import EhkiCore
import Foundation
import Synchronization

public actor Antigravity: ProgramTranslationService, AnsweringService {
    private struct Settings: Encodable {
        struct Permissions: Encodable {
            let deny = ["read_file(*)", "write_file(*)", "read_url(*)", "execute_url(*)", "command(*)", "unsandboxed(*)", "mcp(*)"]
        }

        let toolPermission = "strict"
        let agentMode = ""
        let permissions = Permissions()
    }

    private struct Question: Encodable {
        struct Message: Encodable { let content: String }

        let event = "user"
        let message: Message
    }

    public static let standardFolder = URL.temporaryDirectory.appending(path: "com.SamuraiStudios.Ehki/antigravity")
    static let agent = "ehki-translator"
    private static let program = "agy"

    static let agentFile = agentFile(saying: TranslationRequest.instructions)

    private static func agentFile(saying instructions: String) -> String {
        """
        ---
        name: \(agent)
        description: Translates one dictation into English for Ehki.
        mainAgent: true
        subagent: false
        excludeDefaultComponents: true
        ---

        \(instructions)

        """
    }

    private let runner: any ProgramRunner
    private let folder: ProgramFolder
    private var hasSwept = false
    private var running = 0

    public init(runner: any ProgramRunner = InstalledPrograms(), folder: URL = Antigravity.standardFolder) {
        self.runner = runner
        self.folder = ProgramFolder(root: folder)
    }

    public nonisolated func extraTime(for _: String) -> Duration { ProgramText.extraTime }

    public func account() -> String? {
        guard let program = runner.find(Self.program) else { return nil }
        if !hasSwept {
            hasSwept = true
            Task { await sweep(program) }
        }
        return Self.shown(program)
    }

    public func connect() async throws -> String {
        guard let program = runner.find(Self.program) else { throw SignInProblem.notInstalled }
        do {
            _ = try await models(from: program)
        } catch let problem as TranslationProblem {
            throw switch problem {
            case .signedOut: SignInProblem.programSignedOut
            case .offline: SignInProblem.offline
            case .tooSlow: SignInProblem.tookTooLong
            default: SignInProblem.failed
            }
        }
        return Self.shown(program)
    }

    public func disconnect() async throws -> Bool {
        let isClean = if let program = runner.find(Self.program) { await sweep(program) } else { true }
        try? FileManager.default.removeItem(at: folder.root)
        return isClean
    }

    public func prepare() {}

    public func models() async throws -> [TranslationModel] {
        guard let program = runner.find(Self.program) else { throw TranslationProblem.signedOut }
        return try await models(from: program)
    }

    public func translate(_ text: String, with model: TranslationModel) async throws -> String {
        try await ask(TranslationRequest.instructions, ProgramText.question(text), model, in: "work", limit: .seconds(120))
    }

    public nonisolated var longestQuestion: Int { AIQuestion.longestOnline }

    public func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String {
        try await ask(question.instructions, ProgramText.safe(question.text), model, in: "notes", limit: .seconds(300))
    }

    private func ask(
        _ instructions: String, _ input: String, _ model: TranslationModel, in place: String, limit: Duration
    ) async throws -> String {
        guard let program = runner.find(Self.program) else { throw TranslationProblem.signedOut }
        let work = try workspace(instructions, in: place)
        let log = try logs().appending(path: UUID().uuidString + ".log")
        let heard = AntigravityAnswer()
        let call = try ProgramCall(
            program: program,
            arguments: [
                "--input-format", "stream-json", "--output-format", "stream-json", "--agent", Self.agent,
                "--model", [model.id, model.effort?.rawValue].compactMap(\.self).joined(separator: "-"),
                "--settings", String(decoding: JSONEncoder().encode(Settings()), as: UTF8.self), "--no-server", "--disable-slash-commands",
                "--log-file", log.path,
            ],
            input: JSONEncoder().encode(Question(message: .init(content: input))) + Data("\n".utf8), folder: work,
            environment: ProgramKind.antigravity.quiet, limit: limit
        )
        running += 1
        let end: Result<ProgramAnswer, any Error>
        do {
            end = try await .success(runner.run(call) { heard.take($0) })
        } catch {
            end = .failure(error)
        }
        running -= 1
        let conversation = heard.conversation
        Task.detached { [self] in await forget(conversation, program: program, log: log) }
        let answer = try end.get()
        return try ProgramText.answer(heard.result(orElse: answer))
    }

    private func models(from program: URL) async throws -> [TranslationModel] {
        let answer = try await run(program, ["models"])
        let models = Self.models(in: String(decoding: answer.output, as: UTF8.self))
        guard answer.status == 0, !models.isEmpty else { throw ProgramText.problem(answer) }
        return models
    }

    static func models(in list: String) -> [TranslationModel] {
        var found: [(id: String, name: String, efforts: Set<String>)] = []
        for line in list.split(separator: "\n") {
            let parts = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 else { continue }
            guard let dash = parts[0].lastIndex(of: "-"), let bracket = parts[1].lastIndex(of: "("),
                  let effort = TranslationEffort(rawValue: String(parts[0][parts[0].index(after: dash)...]))
            else {
                if !parts[0].contains("orchestrator") { found.append((parts[0], parts[1], [])) }
                continue
            }
            let id = String(parts[0][..<dash])
            if let index = found.firstIndex(where: { $0.id == id }) {
                found[index].efforts.insert(effort.rawValue)
            } else {
                found.append((id, parts[1][..<bracket].trimmingCharacters(in: .whitespaces), [effort.rawValue]))
            }
        }
        let quick = found.filter { $0.id.contains("helium") || $0.id.contains("flash") }
        let others = found.filter { model in !quick.contains { $0.id == model.id } }
        return (quick + others).map { model in
            TranslationModel(id: model.id, name: model.name, efforts: TranslationEffort.allCases.filter { model.efforts.contains($0.rawValue) })
        }
    }

    private func workspace(_ instructions: String, in place: String) throws -> URL {
        let work = try folder.empty(place)
        let agents = work.appending(path: ".agents/agents")
        do {
            try FileManager.default.createDirectory(at: agents, withIntermediateDirectories: true)
            try Data(Self.agentFile(saying: instructions).utf8).write(to: agents.appending(path: Self.agent + ".md"))
        } catch {
            throw TranslationProblem.failed
        }
        return work
    }

    private func logs() throws -> URL {
        let logs = folder.root.appending(path: "logs")
        do {
            try FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch {
            throw TranslationProblem.failed
        }
        return logs
    }

    private func forget(_ conversation: String?, program: URL, log: URL) async {
        try? FileManager.default.removeItem(at: log)
        guard let conversation else {
            if running == 0 { await sweep(program) }
            return
        }
        _ = try? await run(program, ["conversations", "clean", conversation, "--yes"])
    }

    @discardableResult
    private func sweep(_ program: URL) async -> Bool {
        let answer = try? await run(program, ["conversations", "clean", "--agent", Self.agent, "--older-than", "1s", "--yes"])
        return answer?.status == 0
    }

    private func run(_ program: URL, _ arguments: [String]) async throws -> ProgramAnswer {
        try await runner.run(ProgramCall(program: program, arguments: arguments, folder: folder.empty("errands"), environment: ProgramKind.antigravity.quiet)) { _ in }
    }

    private static func shown(_ program: URL) -> String { (program.path as NSString).abbreviatingWithTildeInPath }
}

private final class AntigravityAnswer: Sendable {
    private struct Event: Decodable {
        struct Start: Decodable { let agent: String? }

        struct Step: Decodable {
            let conversation_id: String?
            let step_type: String?
        }

        struct Result: Decodable {
            let conversation_id: String?
            let status: String
            let response: String?
            let error: String?
        }

        let conversation: String?
        let start: Start?
        let step: Step?
        let result: Result?

        private enum CodingKeys: String, CodingKey {
            case conversation = "conversation_id"
            case start = "init"
            case step = "step_update"
            case result
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            start = try? values.decode(Start.self, forKey: .start)
            step = try? values.decode(Step.self, forKey: .step)
            result = try? values.decode(Result.self, forKey: .result)
            conversation = (try? values.decode(String.self, forKey: .conversation)) ?? step?.conversation_id ?? result?.conversation_id
        }
    }

    private struct State {
        var line = Data()
        var conversation: String?
        var wasOurAgent = false
        var usedTool = false
        var result: Event.Result?
    }

    private let state = Mutex(State())

    var conversation: String? { state.withLock { $0.conversation } }

    func take(_ piece: Data) {
        state.withLock { state in
            for byte in piece {
                guard byte == 0x0A else {
                    state.line.append(byte)
                    continue
                }
                Self.read(state.line, into: &state)
                state.line.removeAll(keepingCapacity: true)
            }
        }
    }

    func result(orElse answer: ProgramAnswer) throws -> String {
        let (result, isPlain) = state.withLock { state in
            Self.read(state.line, into: &state)
            state.line.removeAll()
            return (state.result, state.wasOurAgent && !state.usedTool)
        }
        guard let result else { throw ProgramText.problem(answer) }
        guard result.status == "SUCCESS", answer.status == 0, let english = result.response else { throw ProgramText.problem(result.error ?? "") }
        guard isPlain else { throw TranslationProblem.failed }
        return english
    }

    private static func read(_ line: Data, into state: inout State) {
        guard let event = try? JSONDecoder().decode(Event.self, from: line) else { return }
        if let conversation = event.conversation { state.conversation = conversation }
        if let start = event.start { state.wasOurAgent = start.agent == Antigravity.agent }
        if event.step?.step_type?.lowercased() == "tool" { state.usedTool = true }
        if let result = event.result { state.result = result }
    }
}
#endif
