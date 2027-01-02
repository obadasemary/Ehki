import EhkiCore
@testable import EhkiTranslation
import Foundation
import Synchronization
import Testing

private final class FakePrograms: ProgramRunner {
    typealias Answer = @Sendable (ProgramCall) throws -> ProgramAnswer

    private let seen = Mutex<[(call: ProgramCall, files: [String])]>([])
    private let answer: Answer
    private let isInstalled: Bool
    private let waits: Bool

    init(isInstalled: Bool = true, waits: Bool = false, _ answer: @escaping Answer = { _ in ProgramAnswer() }) {
        self.isInstalled = isInstalled
        self.waits = waits
        self.answer = answer
    }

    var calls: [(call: ProgramCall, files: [String])] { seen.withLock { $0 } }
    var question: (call: ProgramCall, files: [String])? { calls.first { !$0.call.input.isEmpty } }

    func find(_ name: String) -> URL? { isInstalled ? URL(filePath: "/fake/bin/" + name) : nil }

    func run(_ call: ProgramCall, heard: @escaping @Sendable (Data) -> Void) async throws -> ProgramAnswer {
        let files = (FileManager.default.enumerator(atPath: call.folder.path)?.allObjects as? [String] ?? []).sorted()
        seen.withLock { $0.append((call, files)) }
        let answer = try answer(call)
        for piece in stride(from: 0, to: answer.output.count, by: 7) { heard(answer.output.dropFirst(piece).prefix(7)) }
        if waits, !call.input.isEmpty { try await Task.sleep(for: .seconds(60)) }
        return answer
    }
}

private func lines(_ events: [[String: Any]]) -> ProgramAnswer {
    ProgramAnswer(output: Data(events.map { String(decoding: try! JSONSerialization.data(withJSONObject: $0), as: UTF8.self) + "\n" }.joined().utf8))
}

private func said(_ text: String, isError: Bool = false, status: Int32 = 0) -> ProgramAnswer {
    let data = try! JSONSerialization.data(withJSONObject: ["type": "result", "subtype": "success", "is_error": isError, "result": text])
    return ProgramAnswer(status: status, output: data)
}

private let model = TranslationModel(id: "haiku", name: "Haiku", efforts: [.low, .high])
private let dictation = "ابعت الملف لـ sara@example.com"

final class ClaudeCodeTests {
    private let folder = URL.temporaryDirectory.appending(path: "ehki-tests-" + UUID().uuidString)

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func claude(_ runner: FakePrograms) -> ClaudeCode { ClaudeCode(runner: runner, folder: folder) }

    @Test func theDictationGoesInOnlyThroughStandardInput() async throws {
        let runner = FakePrograms { _ in said("Send the file to sara@\u{2060}example.com") }
        #expect(try await claude(runner).translate(dictation, with: model) == "Send the file to sara@example.com")
        let (call, files) = try #require(runner.question)
        #expect(String(decoding: call.input, as: UTF8.self) == "<dictation>ابعت الملف لـ sara@\u{2060}example.com</dictation>")
        #expect(!call.arguments.contains { $0.contains("sara") || $0.contains("ابعت") })
        #expect(!call.environment.values.contains { $0.contains("sara") })
        #expect(files.isEmpty)
    }

    @Test func theAnswerIsFoundWhenClaudeCodeIsSetToShowEveryStep() async throws {
        @Sendable func steps(_ text: String, isError: Bool) throws -> ProgramAnswer {
            try ProgramAnswer(output: JSONSerialization.data(withJSONObject: [
                ["type": "system", "subtype": "init"], ["type": "assistant", "message": ["content": []]],
                ["type": "result", "is_error": isError, "result": text],
            ]))
        }
        #expect(try await claude(FakePrograms { _ in try steps("Good morning", isError: false) }).translate("صباح الخير", with: model) == "Good morning")
        await #expect(throws: TranslationProblem.overLimit) {
            try await claude(FakePrograms { _ in try steps("You've hit your session limit", isError: true) }).translate("نص", with: model)
        }
    }

    @Test func itRunsWithNoToolsNoProjectAndNoSavedChat() async throws {
        let runner = FakePrograms { _ in said("Text") }
        _ = try await claude(runner).translate("نص", with: model)
        let call = try #require(runner.question).call
        func value(_ flag: String) -> String? { call.arguments.firstIndex(of: flag).map { call.arguments[$0 + 1] } }
        #expect(value("--tools") == "" && value("--model") == "haiku" && value("--effort") == "low" && value("--permission-mode") == "dontAsk")
        #expect(value("--system-prompt") == TranslationRequest.instructions)
        for flag in ["-p", "--safe-mode", "--strict-mcp-config", "--disable-slash-commands", "--no-session-persistence"] {
            #expect(call.arguments.contains(flag))
        }
        #expect(call.environment["CLAUDE_CODE_SKIP_PROMPT_HISTORY"] == "1" && call.environment["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] == "1")
    }

    @Test func anythingLeftInTheFolderIsClearedFirst() async throws {
        let work = folder.appending(path: "work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: work.appending(path: "CLAUDE.md"))
        let runner = FakePrograms { _ in said("Text") }
        _ = try await claude(runner).translate("نص", with: model)
        #expect(runner.question?.files.isEmpty == true)
    }

    @Test(arguments: [
        ("Not logged in · Please run /login", TranslationProblem.signedOut), ("You've hit your session limit · resets 3pm", .overLimit),
        ("You’ve hit your weekly limit", .overLimit), ("Server is temporarily limiting requests (not your usage limit)", .failed),
        ("Unable to connect to API", .offline), ("Something else", .failed),
    ])
    func aProblemHasAReasonAndIsNeverWritten(text: String, problem: TranslationProblem) async {
        let runner = FakePrograms { _ in said(text, isError: true, status: 1) }
        await #expect(throws: problem) { try await claude(runner).translate("نص", with: model) }
        let plain = FakePrograms { _ in ProgramAnswer(status: 1, errors: Data(text.utf8)) }
        await #expect(throws: problem) { try await claude(plain).translate("نص", with: model) }
    }

    @Test func connectingOnlyAsksIfItIsSignedIn() async throws {
        let ready = FakePrograms()
        #expect(try await claude(ready).connect() == "/fake/bin/claude")
        #expect(ready.calls.map(\.call.arguments) == [["auth", "status"]])
        await #expect(throws: SignInProblem.programSignedOut) { try await claude(FakePrograms { _ in ProgramAnswer(status: 1) }).connect() }
        await #expect(throws: SignInProblem.notInstalled) { try await claude(FakePrograms(isInstalled: false)).connect() }
    }

    @Test func modelsCarryTheVersionClaudeCodeGivesThem() async throws {
        let list = """
        {"type":"control_response","response":{"subtype":"success","request_id":"models","response":{"models":[
        {"value":"default","displayName":"Default (recommended)"},
        {"value":"opus","displayName":"Opus 5.6","supportedEffortLevels":["low","high","max"]},
        {"value":"haiku","displayName":"Haiku 5.5","supportedEffortLevels":["low"]},
        {"value":"claude-haiku-4-5","displayName":"Haiku 4.5"},
        {"value":"saga","displayName":"Saga 9","supportedEffortLevels":["low","unheard"]}]}}}
        """.replacing("\n", with: "")
        let runner = FakePrograms { _ in ProgramAnswer(status: 0, output: Data(list.utf8)) }
        let models = try await claude(runner).models()
        #expect(runner.question?.call.environment["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] == nil)
        #expect(models.map(\.name) == ["Claude Haiku 5.5", "Claude Opus 5.6", "Claude Haiku 4.5", "Claude Saga 9"])
        #expect(models.map(\.id) == ["haiku", "opus", "claude-haiku-4-5", "saga"])
        #expect(models.map(\.efforts) == [[.low], [.low, .high, .max], [], [.low]])
    }

    @Test func anOlderClaudeCodeStillOffersTheLatestModels() async throws {
        let models = try await claude(FakePrograms { _ in ProgramAnswer(status: 1) }).models()
        #expect(models.map(\.id) == ["haiku", "sonnet", "opus", "fable"])
    }
}

final class AntigravityTests {
    private let folder = URL.temporaryDirectory.appending(path: "ehki-tests-" + UUID().uuidString)
    private static let conversation = "9ec58bfd-4d67"

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func agy(_ runner: FakePrograms) -> Antigravity { Antigravity(runner: runner, folder: folder) }

    private static func events(_ text: String, agent: String = "ehki-translator", step: String = "agent_response", status: String = "SUCCESS") -> ProgramAnswer {
        lines([
            ["event": "init", "conversation_id": conversation, "init": ["agent": agent, "tools": ["read_file", "run_command"]]],
            ["event": "step_update", "step_update": ["conversation_id": conversation, "step_type": step, "state": "DONE"]],
            ["event": "result", "result": ["conversation_id": conversation, "status": status, status == "SUCCESS" ? "response" : "error": text]],
        ])
    }

    private func waitForCleaning(_ runner: FakePrograms) async throws -> [[String]] {
        for _ in 0..<500 {
            let cleanings = runner.calls.map(\.call.arguments).filter { $0.first == "conversations" }
            if !cleanings.isEmpty { return cleanings }
            try await Task.sleep(for: .milliseconds(10))
        }
        return []
    }

    @Test func theDictationGoesInOnlyThroughStandardInput() async throws {
        let runner = FakePrograms { _ in Self.events("Send it to sara@\u{2060}example.com") }
        #expect(try await agy(runner).translate(dictation, with: model) == "Send it to sara@example.com")
        let (call, files) = try #require(runner.question)
        let question = try #require(JSONSerialization.jsonObject(with: call.input) as? [String: Any])
        #expect((question["message"] as? [String: String])?["content"] == "<dictation>ابعت الملف لـ sara@\u{2060}example.com</dictation>")
        #expect(call.input.last == 0x0A && call.input.count { $0 == 0x0A } == 1)
        #expect(!call.arguments.contains { $0.contains("sara") || $0.contains("ابعت") })
        #expect(files == [".agents", ".agents/agents", ".agents/agents/ehki-translator.md"])
        #expect(call.arguments.contains("haiku-low") && call.arguments.contains("--no-server"))
        #expect(call.arguments.starts(with: ["--input-format", "stream-json", "--output-format", "stream-json"]))
        #expect(!call.arguments.contains("-p") && !call.arguments.contains { $0.contains("historySize") })
    }

    @Test func notesNeverTouchTheFolderOfADictation() async throws {
        let runner = FakePrograms { _ in Self.events("Text") }
        let agy = agy(runner)
        _ = try await agy.translate("نص", with: model)
        _ = try await agy.answer(AIQuestion(instructions: "Write notes", text: "نص", longestAnswer: 100), with: model)
        let asked = runner.calls.map(\.call).filter { !$0.input.isEmpty }
        #expect(Set(asked.map(\.folder.path)).count == 2)
        let agents = try asked.map { try String(contentsOf: $0.folder.appending(path: ".agents/agents/ehki-translator.md"), encoding: .utf8) }
        #expect(agents[0].contains(TranslationRequest.instructions) && agents[1].contains("Write notes"))
    }

    @Test func itsOwnAgentHasNoToolsAndOnlyTranslates() {
        #expect(Antigravity.agentFile.contains("\nexcludeDefaultComponents: true\n"))
        #expect(Antigravity.agentFile.contains(TranslationRequest.instructions))
    }

    @Test func theSavedChatIsDeletedAfterEachTranslation() async throws {
        let runner = FakePrograms { _ in Self.events("Text") }
        _ = try await agy(runner).translate("نص", with: model)
        #expect(try await waitForCleaning(runner) == [["conversations", "clean", Self.conversation, "--yes"]])
    }

    @Test func theSavedChatIsDeletedEvenWhenStopped() async throws {
        let runner = FakePrograms(waits: true) { _ in Self.events("Text") }
        let agy = agy(runner)
        let asking = Task { try await agy.translate("نص", with: model) }
        while runner.question == nil { await Task.yield() }
        asking.cancel()
        await #expect(throws: CancellationError.self) { try await asking.value }
        #expect(try await waitForCleaning(runner) == [["conversations", "clean", Self.conversation, "--yes"]])
    }

    @Test func anAnswerFromAnotherAgentOrWithAToolIsNotWritten() async {
        let result: [String: Any] = ["event": "result", "result": ["status": "SUCCESS", "response": "Text"]]
        let unknown = [lines([result]), lines([["event": "init", "init": ["cwd": "/"]], result])]
        for answer in unknown + [Self.events("Text", agent: "default"), Self.events("Text", step: "tool")] {
            await #expect(throws: TranslationProblem.failed) { try await agy(FakePrograms { _ in answer }).translate("نص", with: model) }
        }
    }

    @Test func aProblemHasAReason() async {
        for (text, problem) in [("RESOURCE_EXHAUSTED: quota", TranslationProblem.overLimit), ("authentication required", .signedOut), ("x", .failed)] {
            let failed = FakePrograms { _ in Self.events(text, status: "ERROR") }
            await #expect(throws: problem) { try await agy(failed).translate("نص", with: model) }
            let silent = FakePrograms { _ in ProgramAnswer(status: 1, errors: Data(text.utf8)) }
            await #expect(throws: problem) { try await agy(silent).translate("نص", with: model) }
        }
    }

    @Test func levelsAreGroupedUnderTheirModel() {
        let models = Antigravity.models(in: """
        Fetching available models...
        gemini-4-neon-high\tGemini Neon (High)
        gemini-4-neon-low\tGemini Neon (Low)
        gemini-helium-xhigh\tGemini Helium (XHigh)
        gemini-helium-low\tGemini Helium (Low)
        gemini-pro-orchestrator\tOrchestrator (Carbon)
        claude-opus-5-5-medium\tClaude Opus 5.5 (Medium)
        gemini-9-argon-high\tGemini Argon (High)
        brand-new\tBrand New
        """)
        #expect(models.map(\.id) == ["gemini-helium", "gemini-4-neon", "claude-opus-5-5", "gemini-9-argon", "brand-new"])
        #expect(models.map(\.name) == ["Gemini Helium", "Gemini Neon", "Claude Opus 5.5", "Gemini Argon", "Brand New"])
        #expect(models.last?.efforts == [])
        #expect(models[0].efforts == [.low, .xhigh] && models[0].effort == .low)
    }

    @Test func connectingOnlyListsModels() async throws {
        let ready = FakePrograms { _ in ProgramAnswer(output: Data("gemini-helium-low\tGemini Helium (Low)\n".utf8)) }
        #expect(try await agy(ready).connect() == "/fake/bin/agy")
        #expect(ready.calls.map(\.call.arguments) == [["models"]])
        let signedOut = FakePrograms { _ in ProgramAnswer(status: 1, errors: Data("Error: authentication required".utf8)) }
        await #expect(throws: SignInProblem.programSignedOut) { try await agy(signedOut).connect() }
        await #expect(throws: SignInProblem.notInstalled) { try await agy(FakePrograms(isInstalled: false)).connect() }
    }

    @Test func disconnectingSaysIfChatsMayRemain() async throws {
        #expect(try await agy(FakePrograms()).disconnect())
        #expect(try await !agy(FakePrograms { _ in ProgramAnswer(status: 1) }).disconnect())
    }
}

final class InstalledProgramsTests {
    private let folder = URL.temporaryDirectory.appending(path: "ehki-tests-" + UUID().uuidString)
    private let runner: InstalledPrograms

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        runner = InstalledPrograms(folders: [folder], grace: .milliseconds(300))
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func shell(_ script: String, input: String = "", limit: Duration = .seconds(20)) -> ProgramCall {
        ProgramCall(program: URL(filePath: "/bin/sh"), arguments: ["-c", script], input: Data(input.utf8), folder: folder, environment: ["MARK": "here"],
                    limit: limit)
    }

    private func wait(for file: String) async throws -> String {
        for _ in 0..<500 {
            if let text = try? String(contentsOf: folder.appending(path: file), encoding: .utf8), !text.isEmpty { return text }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TranslationProblem.failed
    }

    @Test func itReadsTheAnswerAndTheStatus() async throws {
        let answer = try await runner.run(shell("cat; echo \"$MARK\" >&2; exit 3", input: String(repeating: "نص طويل ", count: 20_000))) { _ in }
        #expect(answer.status == 3)
        #expect(String(decoding: answer.output, as: UTF8.self) == String(repeating: "نص طويل ", count: 20_000))
        #expect(String(decoding: answer.errors, as: UTF8.self) == "here\n")
    }

    @Test func aProgramThatNeverReadsIsHarmless() async throws {
        let answer = try await runner.run(shell("exec 0<&-; exit 0", input: String(repeating: "x", count: 500_000))) { _ in }
        #expect(answer.status == 0)
    }

    @Test func tooSlowIsStopped() async {
        await #expect(throws: TranslationProblem.tooSlow) { try await runner.run(shell("sleep 30", limit: .milliseconds(200))) { _ in } }
    }

    @Test func stoppingEndsEvenAProgramThatRefuses() async throws {
        let call = shell("trap '' TERM; echo $$ > pid; while :; do sleep 0.05; done")
        let running = Task { [runner] in try await runner.run(call) { _ in } }
        let process = try #require(pid_t(try await wait(for: "pid").trimmingCharacters(in: .whitespacesAndNewlines)))
        running.cancel()
        await #expect(throws: CancellationError.self) { try await running.value }
        #expect(kill(process, 0) == -1 && errno == ESRCH)
    }

    @Test func stoppingAlsoEndsWhatTheProgramStarted() async throws {
        let running = Task { [runner, call = shell("sleep 30 & echo $! > pid; wait")] in try await runner.run(call) { _ in } }
        let helper = try #require(pid_t(try await wait(for: "pid").trimmingCharacters(in: .whitespacesAndNewlines)))
        running.cancel()
        await #expect(throws: CancellationError.self) { try await running.value }
        for _ in 0..<100 where kill(helper, 0) == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(kill(helper, 0) == -1 && errno == ESRCH)
    }

    @Test func onlyAProgramThatCanRunIsFound() throws {
        let file = folder.appending(path: "claude")
        try Data("#!/bin/sh\n".utf8).write(to: file)
        #expect(runner.find("claude") == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        #expect(runner.find("claude") == file)
        try FileManager.default.createDirectory(at: folder.appending(path: "agy"), withIntermediateDirectories: true)
        #expect(runner.find("agy") == nil)
    }
}
