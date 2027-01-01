import EhkiCore
@testable import EhkiEngines
import Foundation
import Testing

@Suite(.serialized)
struct ListenerHelperTests {
    private static let noModel = URL(filePath: "/usr/bin/true")

    private func wait(upTo seconds: Double = 5, until done: () async -> Bool) async throws -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            if await done() { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    private func isAlive(_ process: Int32) -> Bool { kill(process, 0) == 0 }

    @Test func scoresEveryFrameTheSameInOneGoOrInParts() async throws {
        let helper = Fixtures.listener(speechModel: Self.noModel)
        var random = SystemRandomNumberGenerator()
        let noise = (0..<50_000).map { _ in Float.random(in: -0.1...0.1, using: &random) }
        let whole = try await helper.voice(in: noise) + helper.voice(in: [])
        var parts: [Float] = []
        for start in stride(from: 0, to: noise.count, by: 7001) {
            parts += try await helper.voice(in: Array(noise[start..<min(noise.count, start + 7001)]))
        }
        parts += try await helper.voice(in: [])
        #expect(whole.count == 98)
        #expect(whole == parts)
        await helper.stop()
    }

    @Test func brokenSamplesAreSilence() async throws {
        let helper = Fixtures.listener(speechModel: Self.noModel)
        let found = try await helper.voice(in: [Float](repeating: .nan, count: 1024) + [.infinity, -.infinity] + [Float](repeating: 1e30, count: 510))
        #expect(found.count == 3)
        #expect(found.allSatisfy { $0.isFinite })
        await helper.stop()
    }

    @Test func aFileThatIsNotAModelIsAnError() async {
        let helper = Fixtures.listener(speechModel: Self.noModel)
        await #expect(throws: EngineError.cannotLoad("true")) { try await helper.hear([0, 0], language: .automatic) }
        #expect(await !helper.isRunning)
    }

    @Test func aMissingModelIsAnError() async {
        let helper = Fixtures.listener(speechModel: URL(filePath: "/no"))
        await #expect(throws: EngineError.modelMissing) { try await helper.voice(in: [0]) }
    }

    @Test func aHelperThatQuitsIsAnErrorAndNotACrash() async {
        for path in ["/usr/bin/true", "/no"] {
            let helper = ListenerHelper(executable: URL(filePath: path), voiceModel: Fixtures.voiceModel, speechModel: Self.noModel)
            await #expect(throws: EngineError.serverStopped) { try await helper.voice(in: [Float](repeating: 0, count: 480_000)) }
        }
    }

    @Test func startsAgainAfterACrash() async throws {
        let helper = Fixtures.listener(speechModel: Self.noModel)
        _ = try await helper.voice(in: [Float](repeating: 0, count: 512))
        kill(try #require(await helper.processIdentifier), SIGKILL)
        let source = SampleSource([Float](repeating: 0, count: 16000))
        #expect(try await VoiceCheck(helper: helper).probabilities(of: source).count == 32)
        await helper.stop()
    }

    @Test func aHelperThatHangsIsStopped() async throws {
        let helper = ListenerHelper(
            executable: URL(filePath: "/usr/bin/yes"), voiceModel: Fixtures.voiceModel, speechModel: Self.noModel, answerLimit: .milliseconds(300)
        )
        await #expect(throws: EngineError.serverStopped) { try await helper.voice(in: [0]) }
    }

    @Test func stopsWhenIdle() async throws {
        let helper = Fixtures.listener(speechModel: Self.noModel, idleLimit: .milliseconds(300))
        _ = try await helper.voice(in: [0])
        let process = try #require(await helper.processIdentifier)
        #expect(isAlive(process))
        #expect(try await wait { await !helper.isRunning && !isAlive(process) })
    }

    @Test func staysLoadedWhileAsked() async throws {
        let helper = Fixtures.listener(speechModel: Self.noModel, idleLimit: .milliseconds(200))
        await helper.keepLoaded(true)
        _ = try await helper.voice(in: [0])
        try await Task.sleep(for: .milliseconds(600))
        #expect(await helper.isRunning)
        await helper.keepLoaded(false)
        #expect(try await wait { await !helper.isRunning })
    }

    @Test func preparingWithoutAModelIsAnError() async {
        let helper = Fixtures.listener(speechModel: Self.noModel)
        await #expect(throws: EngineError.cannotLoad("true")) { try await helper.prepare() }
    }

    @Test func quitsWhenItsOwnerDisappears() async throws {
        let owner = Process()
        let output = Pipe()
        owner.executableURL = URL(filePath: "/bin/bash")
        owner.arguments = ["-c", "sleep 60 | \"$0\" \"$1\" \"$1\" & echo $!; wait", Fixtures.listenerHelper.path, Fixtures.voiceModel.path]
        owner.standardOutput = output
        try owner.run()
        let line = output.fileHandleForReading.availableData
        let process = try #require(Int32(String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(isAlive(process))
        #expect(try await wait {
            let end = Process()
            end.executableURL = URL(filePath: "/usr/bin/pkill")
            end.arguments = ["-9", "-P", "\(owner.processIdentifier)", "sleep"]
            try? end.run()
            return !isAlive(process)
        })
        owner.terminate()
    }
}

@Suite(.serialized)
struct CohereEngineTests {
    private static let model = [
        URL.applicationSupportDirectory.appending(path: "Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf"),
        URL(filePath: ProcessInfo.processInfo.environment["EHKI_COHERE"] ?? "/no"),
    ].first { FileManager.default.fileExists(atPath: $0.path) }
    private static let canRun = Fixtures.hasRecordings && model != nil

    private func engine() throws -> CohereEngine {
        CohereEngine(helper: Fixtures.listener(speechModel: try #require(Self.model)))
    }

    private func meeting() throws -> [Float] {
        let pause = [Float](repeating: 0, count: Audio.sampleRate * 6)
        return try pause + Fixtures.samples("04") + pause + Fixtures.samples("05") + pause + Fixtures.samples("06") + pause
    }

    @Test(.enabled(if: canRun)) func hearsEachPieceAtItsPlace() async throws {
        let engine = try engine()
        var pieces: [HeardPiece] = []
        for try await piece in engine.pieces(of: SampleSource(try meeting())) { pieces.append(piece) }
        #expect(pieces.count == 3)
        #expect(pieces[1].text.contains("فاكهة") && pieces.allSatisfy { !$0.text.isEmpty })
        #expect((5.5...11).contains(pieces[0].start) && zip(pieces, pieces.dropFirst()).allSatisfy { $0.end + 5 < $1.start })
        #expect(pieces.allSatisfy { $0.isComplete })
        var rest: [HeardPiece] = []
        for try await piece in engine.pieces(of: SampleSource(try meeting()), after: pieces[0].end) { rest.append(piece) }
        #expect(rest == Array(pieces.dropFirst()))
        await engine.helper.stop()
    }

    @Test(.enabled(if: canRun)) func aCrashInTheMiddleLosesNothing() async throws {
        let engine = try engine()
        var texts: [String] = []
        for try await piece in engine.pieces(of: SampleSource(try meeting())) {
            texts.append(piece.text)
            if let process = await engine.helper.processIdentifier { kill(process, SIGKILL) }
        }
        #expect(texts.count == 3)
        #expect(texts.allSatisfy { !$0.isEmpty })
        await engine.helper.stop()
    }

    @Test(.enabled(if: canRun)) func stoppingEarlyEndsTheHelper() async throws {
        let engine = CohereEngine(helper: Fixtures.listener(speechModel: try #require(Self.model), idleLimit: .milliseconds(200)))
        for try await _ in engine.pieces(of: SampleSource(try meeting())) { break }
        try await Task.sleep(for: .seconds(2))
        #expect(await !engine.helper.isRunning)
    }

    @Test func silenceNeedsNoModelInMemory() async throws {
        let engine = CohereEngine(helper: Fixtures.listener(speechModel: URL(filePath: "/usr/bin/true")))
        for try await piece in engine.pieces(of: SampleSource([Float](repeating: 0, count: Audio.sampleRate * 90))) {
            Issue.record("Heard \(piece)")
        }
        for try await piece in engine.pieces(of: SampleSource([])) { Issue.record("Heard \(piece)") }
        await engine.helper.stop()
    }

    @Test func wordsInOtherAlphabetsAreDropped() {
        #expect(CohereEngine.withoutOtherAlphabets("うん。") == "")
        #expect(CohereEngine.withoutOtherAlphabets("الـ deploy بكرة، الساعة 5 Привет café") == "الـ deploy بكرة، الساعة 5 café")
    }

    @Test func aShortAnswerIsCertainOnlyWhenBothReadingsAgree() {
        func choose(_ free: String, _ arabic: String) -> CohereEngine.Answer {
            CohereEngine.choose(free: .init(text: free, isComplete: true), arabic: .init(text: arabic, isComplete: true))
        }
        #expect(choose("لا", "لأ.") == .init(text: "لأ.", isCertain: true, isComplete: true))
        #expect(choose("Yes.", "إس") == .init(text: "Yes.", isCertain: true, isComplete: true))
        #expect(choose("Mexico.", "بس كده") == .init(text: "بس كده", isCertain: false, isComplete: true))
        #expect(choose("うん。", "أه") == .init(text: "أه", isCertain: false, isComplete: true))
        #expect(choose("Yeah.", "") == .init(text: "", isCertain: false, isComplete: true))
    }
}
