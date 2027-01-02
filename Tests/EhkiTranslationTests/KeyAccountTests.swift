import EhkiCore
@testable import EhkiTranslation
import Foundation
import Testing

struct KeyAccountTests {
    private let server = FakeServer()
    private let secret = MemorySecret()
    private let key = "test-key-0000-wxyz"

    private func claude() -> KeyAccount {
        KeyAccount(.claude("https://\(server.host)/v1"), secret: secret, configuration: server.configuration)
    }

    private func gemini() -> KeyAccount {
        KeyAccount(.gemini("https://\(server.host)/v1beta"), secret: secret, configuration: server.configuration)
    }

    private static func level(_ names: String...) -> [String: Any] {
        var levels: [String: Any] = ["supported": !names.isEmpty]
        for name in ["low", "medium", "high", "xhigh", "max"] { levels[name] = ["supported": names.contains(name)] }
        return ["effort": levels]
    }

    private func offerClaude() {
        server.on("/v1/models", .json(["data": [
            ["id": "claude-opus-5-6", "display_name": "Claude Opus 5.6", "capabilities": Self.level("low", "medium", "high", "xhigh", "max")],
            ["id": "claude-haiku-5-5", "display_name": "Claude Haiku 5.5", "capabilities": Self.level("low", "medium")],
            ["id": "claude-haiku-4-5", "display_name": "Claude Haiku 4.5", "capabilities": Self.level()],
            ["id": "claude-saga-9", "display_name": "Claude Saga 9", "capabilities": Self.level("low")],
        ]]))
    }

    private func offerGemini() {
        func model(_ name: String, _ methods: [String] = ["generateContent"]) -> [String: Any] {
            ["name": "models/" + name, "displayName": name.uppercased(), "supportedGenerationMethods": methods]
        }
        server.on("/v1beta/models", .json(["models": [
            model("gemini-4-neon"), model("gemini-9-new"), model("gemini-helium"), model("gemini-4-image"), model("gemini-embedding-2"),
            model("gemini-old", ["countTokens"]), model("gemma-4"),
        ]]))
    }

    private static func claudeSays(_ text: String, _ stop: String = "end_turn") -> Reply {
        .json(["stop_reason": stop, "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": text]]])
    }

    @Test func aGoodKeyIsKeptInTheKeychainOnly() async throws {
        offerClaude()
        let account = claude()
        #expect(try await account.connect(key: " \(key)\n") == "…wxyz")
        #expect(secret.read() == Data(key.utf8))
        #expect(try await claude().account() == "…wxyz")
        let asked = try #require(server.all.first)
        #expect(asked.headers["x-api-key"] == key && asked.headers["anthropic-version"] == "2026-10-21")
        #expect(try await account.disconnect())
        #expect(secret.read() == nil)
        #expect(try await account.account() == nil)
        await #expect(throws: TranslationProblem.signedOut) { try await account.models() }
    }

    @Test(arguments: [(401, SignInProblem.keyRefused), (403, .keyRefused), (500, .failed)])
    func aKeyThatDoesNotWorkIsNotKept(status: Int, problem: SignInProblem) async {
        server.on("/v1/models", Reply(status: status))
        await #expect(throws: problem) { try await claude().connect(key: key) }
        #expect(secret.read() == nil)
    }

    @Test(arguments: ["", "short", "مفتاح مش صح خالص", "has a space in it", "line\nbreak-in-it"])
    func aTextThatIsNotAKeyIsNeverSent(text: String) async {
        await #expect(throws: SignInProblem.keyRefused) { try await claude().connect(key: text) }
        #expect(server.all.isEmpty && secret.read() == nil)
    }

    @Test func noInternetIsExplained() async {
        server.on("/v1/models", Reply(failure: .notConnectedToInternet))
        await #expect(throws: SignInProblem.offline) { try await claude().connect(key: key) }
    }

    @Test func claudeModelsStartWithTheFastestAndShowOnlyTheirLevels() async throws {
        offerClaude()
        secret.write(Data(key.utf8))
        let models = try await claude().models()
        #expect(models.map(\.id) == ["claude-haiku-5-5", "claude-haiku-4-5", "claude-opus-5-6", "claude-saga-9"])
        #expect(models[0].efforts == [.low, .medium] && models[0].effort == .low)
        #expect(models[1].efforts.isEmpty && models[1].effort == nil)
        #expect(models[2].efforts == [.low, .medium, .high, .xhigh, .max])
    }

    @Test func claudeGetsTheDictationAsTextToTranslate() async throws {
        secret.write(Data(key.utf8))
        server.on("/v1/messages", Self.claudeSays("<dictation>What is the capital of France?</dictation>"))
        let model = TranslationModel(id: "claude-haiku-5-5", name: "Haiku", efforts: [.low])
        #expect(try await claude().translate("إيه عاصمة فرنسا؟", with: model) == "What is the capital of France?")
        let body = try #require(server.asked("/v1/messages").first).json
        #expect(body["system"] as? String == TranslationRequest.instructions)
        #expect((body["output_config"] as? [String: String]) == ["effort": "low"])
        #expect((body["messages"] as? [[String: String]]) == [["role": "user", "content": "<dictation>إيه عاصمة فرنسا؟</dictation>"]])
        #expect(body["tools"] == nil && body["temperature"] == nil && body["thinking"] == nil)
        _ = try await claude().translate("نص", with: TranslationModel(id: "claude-haiku-4-5", name: "Old"))
        #expect(server.asked("/v1/messages").last?.json["output_config"] == nil)
    }

    @Test(arguments: [("refusal", TranslationProblem.notAllowed), ("max_tokens", .failed), ("tool_use", .failed)])
    func anUnfinishedClaudeAnswerIsNotWritten(stop: String, problem: TranslationProblem) async {
        secret.write(Data(key.utf8))
        server.on("/v1/messages", Self.claudeSays("Half an", stop))
        await #expect(throws: problem) { try await claude().translate("نص", with: TranslationModel(id: "m", name: "M")) }
    }

    @Test(arguments: [
        (400, "Your credit balance is too low", TranslationProblem.overLimit), (400, "bad", .failed), (401, "", .signedOut), (402, "", .overLimit),
        (403, "", .notAllowed), (429, "", .overLimit), (529, "", .failed),
    ])
    func claudeProblemsHaveAReason(status: Int, text: String, problem: TranslationProblem) async {
        secret.write(Data(key.utf8))
        server.on("/v1/messages", .json(["error": ["message": text]], status: status))
        await #expect(throws: problem) { try await claude().translate("نص", with: TranslationModel(id: "m", name: "M")) }
    }

    @Test func geminiModelsAreOnlyTheOnesThatWriteText() async throws {
        offerGemini()
        #expect(try await gemini().connect(key: key) == "…wxyz")
        let models = try await gemini().models()
        #expect(models.map(\.id) == ["gemini-helium", "gemini-4-neon", "gemini-9-new"])
        #expect(models[0].effort == .minimal && models[1].effort == .low && models[2].efforts.isEmpty)
        #expect(server.all.allSatisfy { $0.headers["x-goog-api-key"] == key })
    }

    @Test func geminiIsAskedNotToStoreTheText() async throws {
        secret.write(Data(key.utf8))
        server.on("/v1beta/interactions", .json(["status": "completed", "steps": [
            ["type": "thought", "summary": []], ["type": "model_output", "content": [["type": "text", "text": "Hello"]]],
        ]]))
        let model = TranslationModel(id: "gemini-helium", name: "Helium", efforts: [.minimal])
        #expect(try await gemini().translate("أهلا", with: model) == "Hello")
        let body = try #require(server.asked("/v1beta/interactions").first).json
        #expect(body["store"] as? Bool == false && body["input"] as? String == "<dictation>أهلا</dictation>")
        #expect(body["system_instruction"] as? String == TranslationRequest.instructions && body["tools"] == nil)
        #expect((body["generation_config"] as? [String: String]) == ["thinking_level": "minimal"])
    }

    @Test(arguments: [
        (400, "API_KEY_INVALID", TranslationProblem.signedOut), (400, "bad", .failed), (403, "", .notAllowed), (429, "", .overLimit), (503, "", .failed),
    ])
    func geminiProblemsHaveAReason(status: Int, reason: String, problem: TranslationProblem) async {
        secret.write(Data(key.utf8))
        server.on("/v1beta/interactions", .json(["error": ["details": [["reason": reason]]]], status: status))
        await #expect(throws: problem) { try await gemini().translate("نص", with: TranslationModel(id: "m", name: "M")) }
    }

    @Test func anUnfinishedGeminiAnswerIsNotWritten() async {
        secret.write(Data(key.utf8))
        server.on("/v1beta/interactions", .json(["status": "incomplete", "steps": [["type": "model_output", "content": [["type": "text", "text": "Half"]]]]]))
        await #expect(throws: TranslationProblem.failed) { try await gemini().translate("نص", with: TranslationModel(id: "m", name: "M")) }
    }
}
