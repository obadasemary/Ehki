import EhkiCore
@testable import EhkiEngines
import Foundation
import Testing

struct CohereDictationTests {
    private func listener(answering answer: String, status: Int = 0) throws -> CohereDictation {
        let script = FileManager.default.temporaryDirectory.appending(path: "ehki-listener-\(UUID().uuidString)")
        let text = Data(answer.utf8)
        let header = [UInt32(status), UInt32(text.count)].flatMap { value in withUnsafeBytes(of: value.littleEndian) { Array($0) } }
        let bytes = (header + text).map { String(format: "\\%03o", $0) }.joined()
        try Data("#!/bin/bash\nwhile [ \"$(dd bs=5 count=1 2>/dev/null | wc -c)\" -eq 5 ]; do head -c 64 >/dev/null; printf '\(bytes)'; done\n".utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return CohereDictation(helper: ListenerHelper(
            executable: script, voiceModel: Fixtures.voiceModel, speechModel: URL(filePath: "/usr/bin/true"), answerLimit: .seconds(60)
        ))
    }

    private let samples = [Float](repeating: 0.1, count: 16)

    @Test func writesWhatWasHeard() async throws {
        let listener = try listener(answering: " راجع الـ pull request. ")
        #expect(try await listener.transcribe(samples, language: .automatic) == "راجع الـ pull request.")
        #expect(try await listener.transcribe([], language: .automatic) == "")
        await listener.helper.stop()
    }

    @Test(arguments: [("تمام", 18), ("تمام", 19), (String(repeating: "I'm like, ", count: 40), 0), ("ありがとう", 0)])
    func aBadAnswerIsNeverWritten(answer: String, status: Int) async throws {
        let listener = try listener(answering: answer, status: status)
        await #expect(throws: EngineError.badAnswer) { try await listener.transcribe(samples, language: .automatic) }
        await listener.helper.stop()
    }

    @Test @MainActor func tinyASRWritesWhenCohereRepeatsItself() async throws {
        let listener = try listener(answering: String(repeating: "لا ", count: 60))
        let inserter = Inserter()
        let session = DictationSession(recorder: Microphone(), tinyASR: Quick(), large: [.cohere: listener], inserter: inserter) {
            DictationOptions(listener: .cohere, language: .automatic, cleanup: Cleanup(words: WordList(own: [])))
        }
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["تمام"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: true)))
        await listener.helper.stop()
    }

    @Test(arguments: [
        (String(repeating: "I'm like, ", count: 8), true), (String(repeating: "و بعدين قال لي ", count: 9), true),
        ("بداية عادية " + String(repeating: "آه ", count: 12), true),
        ("لا لا لا لا مش كده", false), ("one two three one two three one two three", false), ("", false), ("تمام", false),
    ])
    func noticesRepetition(text: String, isStuck: Bool) {
        #expect(CohereDictation.isStuck(text) == isStuck)
    }

    @Test func noticesOtherAlphabets() {
        #expect(CohereDictation.hasOtherAlphabets("うん。"))
        #expect(CohereDictation.hasOtherAlphabets("تمام Привет"))
        #expect(!CohereDictation.hasOtherAlphabets("الـ deploy  بكرة، الساعة 5 café"))
    }
}

private actor Microphone: Recording {
    func start() {}
    func stop() -> [Float] { [Float](repeating: 0.1, count: 16) }
}

private struct Quick: SpeechEngine {
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { "تمام" }
}

@MainActor
private final class Inserter: Inserting {
    let lastPlace = TypingPlace()
    var texts: [String] = []
    func rememberTarget() {}
    func insert(_ text: String) -> InsertionResult {
        texts.append(text)
        return .inserted
    }
}
