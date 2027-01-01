import EhkiCore
import Testing

private struct Broken: Error {}

private actor FakeRecorder: Recording {
    var starts = 0
    var stops = 0
    let fails: Bool
    init(fails: Bool = false) { self.fails = fails }
    func start() throws {
        starts += 1
        if fails { throw Broken() }
    }
    func stop() -> [Float] {
        stops += 1
        return [0.1, 0.2]
    }
}

private actor FakeEngine: SpeechEngine {
    let result: Result<String, Broken>
    let delay: Duration
    var calls = 0
    init(_ text: String, delay: Duration = .zero) {
        result = .success(text)
        self.delay = delay
    }
    init(failing: Void) {
        result = .failure(Broken())
        delay = .zero
    }
    func prepare() {}
    func transcribe(_ samples: [Float], language: SpokenLanguage) async throws -> String {
        calls += 1
        try await Task.sleep(for: delay)
        return try result.get()
    }
}

@MainActor
private final class FakeInserter: Inserting {
    var texts: [String] = []
    var targets = 0
    var result = InsertionResult.inserted
    func rememberTarget() { targets += 1 }
    func insert(_ text: String) -> InsertionResult {
        texts.append(text)
        return result
    }
}

@MainActor
struct DictationSessionTests {
    private let recorder = FakeRecorder()
    private let inserter = FakeInserter()

    private func session(
        _ listener: Listener,
        tiny: FakeEngine,
        qwen: FakeEngine = FakeEngine("qwen"),
        recorder: FakeRecorder? = nil,
        keepsLastFor: Duration = .seconds(60)
    ) -> DictationSession {
        DictationSession(
            recorder: recorder ?? self.recorder, tinyASR: tiny, qwenCleo: qwen, inserter: inserter, patience: .milliseconds(80),
            keepsLastFor: keepsLastFor
        ) {
            DictationOptions(listener: listener, language: .automatic, cleanup: Cleanup(words: WordList(own: [])))
        }
    }

    @Test func writesWhatTinyASRHeard() async {
        let qwen = FakeEngine("qwen")
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), qwen: qwen)
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: false)))
        #expect(session.lastText == "tiny")
        #expect(await qwen.calls == 0)
    }

    @Test func writesWhatQwenCleoHeard() async {
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["qwen"])
    }

    @Test(arguments: [0, 1, 2])
    func tinyASRTakesOver(kind: Int) async {
        let qwen = [FakeEngine(failing: ()), FakeEngine("late", delay: .seconds(5)), FakeEngine("")][kind]
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"), qwen: qwen)
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: true)))
    }

    @Test func silenceNeverReachesQwenCleo() async {
        let qwen = FakeEngine("made up")
        let session = session(.qwenCleo, tiny: FakeEngine(""), qwen: qwen)
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.noSpeech))
        #expect(inserter.texts.isEmpty)
        #expect(await qwen.calls == 0)
    }

    @Test func refusedTextIsKept() async {
        inserter.result = .refused
        let session = session(.tinyASR, tiny: FakeEngine("keep me"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.written(.refused, usedBackup: false)))
        #expect(session.lastText == "keep me")
    }

    @Test func cancellingWhileListeningWritesNothing() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.cancel()
        await session.waitUntilDone()
        #expect(session.phase == .idle)
        #expect(inserter.texts.isEmpty)
        #expect(await recorder.stops == 1)
    }

    @Test func cancellingWhileWorkingWritesNothing() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny", delay: .milliseconds(200)))
        session.begin()
        session.finish()
        try? await Task.sleep(for: .milliseconds(40))
        session.cancel()
        await session.waitUntilDone()
        #expect(session.phase == .idle)
        #expect(inserter.texts.isEmpty)
    }

    @Test func oneDictationAtATime() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny", delay: .milliseconds(50)))
        #expect(session.begin())
        #expect(!session.begin())
        session.finish()
        #expect(!session.begin())
        await session.waitUntilDone()
        #expect(session.begin())
        #expect(inserter.targets == 2)
    }

    @Test func aSecondTapRightAfterACancelIsHeard() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.cancel()
        #expect(session.begin())
        session.lock()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(await recorder.starts == 2)
        #expect(await recorder.stops == 2)
    }

    @Test func aBrokenMicrophoneIsReported() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), recorder: FakeRecorder(fails: true))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.microphoneFailed))
    }

    @Test func bothListenersFailing() async {
        let session = session(.qwenCleo, tiny: FakeEngine(failing: ()), qwen: FakeEngine(failing: ()))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.listenerFailed))
    }

    @Test func whatWasHeardIsHandedOverAfterInserting() async {
        let session = DictationSession(
            recorder: recorder, tinyASR: FakeEngine("ابعت الميرج"), qwenCleo: FakeEngine(failing: ()), inserter: inserter
        ) {
            DictationOptions(
                listener: .qwenCleo, language: .automatic, cleanup: Cleanup(words: WordList(own: [], builtIn: BuiltInWords.developer))
            )
        }
        var written: [WrittenDictation] = []
        var insertedBefore = 0
        session.onWrite = {
            written.append($0)
            insertedBefore = self.inserter.texts.count
        }
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(written.map(\.text) == ["ابعت الـ merge"])
        #expect(written.map(\.heard) == ["ابعت الميرج"])
        #expect(written.map(\.listener) == [.tinyASR])
        #expect(insertedBefore == 1)
    }

    @Test(arguments: [false, true])
    func escCanBeUndone(whileWorking: Bool) async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny", delay: .milliseconds(100)))
        session.begin()
        if whileWorking {
            session.finish()
            try? await Task.sleep(for: .milliseconds(40))
        }
        session.cancel(offeringUndo: true)
        if whileWorking { await session.waitUntilDone() }
        #expect(session.phase == .finished(.cancelled))
        #expect(!session.isBusy)
        #expect(inserter.texts.isEmpty)
        session.undo()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(inserter.targets == 1)
        #expect(await recorder.starts == 1)
    }

    @Test func aTapOffersNoUndo() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.cancel()
        await session.waitUntilDone()
        session.undo()
        #expect(session.phase == .idle)
        #expect(!session.canRetry)
    }

    @Test func aNewDictationReplacesTheOneOnOffer() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.cancel(offeringUndo: true)
        await session.waitUntilDone()
        #expect(session.canRetry)
        #expect(session.begin())
        session.lock()
        session.cancel()
        await session.waitUntilDone()
        #expect(!session.canRetry)
    }

    @Test func aTapKeepsTheLastDictation() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        session.begin()
        session.cancel()
        await session.waitUntilDone()
        #expect(session.lastText == "tiny")
        #expect(session.canRetry)
    }

    @Test func retryAfterAFailureInserts() async {
        let engine = FlakyEngine()
        let session = DictationSession(recorder: recorder, tinyASR: engine, qwenCleo: engine, inserter: inserter) {
            DictationOptions(listener: .tinyASR, language: .automatic, cleanup: Cleanup(words: WordList(own: [])))
        }
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.listenerFailed))
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == ["second time"])
        #expect(inserter.targets == 2)
    }

    @Test func retryNeverInsertsTheSameDictationTwice() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.refused, usedBackup: false)))
        #expect(session.lastText == "tiny")
    }

    @Test func theLastDictationIsForgottenInTime() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), keepsLastFor: .milliseconds(60))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.canRetry)
        try? await Task.sleep(for: .milliseconds(250))
        #expect(!session.canRetry)
        #expect(session.lastText == nil)
    }

    @Test(arguments: [[true, false, false], [false, true, false], [false, false, true]], [0, 1, 2])
    func aPasswordFieldIsNeverHandedOver(isPrivate: [Bool], path: Int) async {
        var answers = isPrivate + Array(repeating: false, count: 10)
        let session = DictationSession(
            recorder: recorder, tinyASR: FakeEngine("secret"), qwenCleo: FakeEngine(""), inserter: inserter,
            place: {
                let answer = answers.removeFirst()
                return TypingPlace(isPrivate: Task { answer })
            }
        ) {
            DictationOptions(listener: .tinyASR, language: .automatic, cleanup: Cleanup(words: WordList(own: [])))
        }
        var written: [WrittenDictation] = []
        session.onWrite = { written.append($0) }
        session.begin()
        if path == 1 {
            session.cancel(offeringUndo: true)
            session.undo()
        } else if path == 2 {
            session.cancel(offeringUndo: true)
            await session.waitUntilDone()
            session.retry()
        } else {
            session.finish()
        }
        await session.waitUntilDone()
        #expect(inserter.texts == ["secret"])
        let asked = isPrivate.count + 10 - answers.count
        #expect(written.isEmpty == isPrivate.prefix(asked).contains(true))
    }

    @Test func aMicrophoneThatNeverStartedHasNothingToUndo() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), recorder: FakeRecorder(fails: true))
        session.begin()
        session.cancel(offeringUndo: true)
        session.undo()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.noSpeech))
    }
}

private actor FlakyEngine: SpeechEngine {
    var calls = 0
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) throws -> String {
        calls += 1
        if calls == 1 { throw Broken() }
        return "second time"
    }
}
