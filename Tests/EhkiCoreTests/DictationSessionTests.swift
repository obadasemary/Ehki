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
    private var interruption: AsyncStream<Void>.Continuation?
    private(set) var waiting = 0
    func untilInterrupted() async {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        interruption = continuation
        waiting += 1
        for await _ in stream { break }
        waiting -= 1
    }
    func interrupt() { interruption?.yield() }
}

private actor FakeEngine: SpeechEngine {
    let result: Result<String, Broken>
    let delay: Duration
    var calls = 0
    private(set) var languages: [SpokenLanguage] = []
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
        languages.append(language)
        try await Task.sleep(for: delay)
        return try result.get()
    }
}

@MainActor
private final class FakeInserter: Inserting {
    var texts: [String] = []
    var targets = 0
    var result = InsertionResult.inserted
    var privacy: [Bool] = []
    var looks = 0
    var delay = Duration.zero
    private(set) var lastPlace = TypingPlace()
    func rememberTarget() {
        targets += 1
        look()
    }
    func insert(_ text: String) async -> InsertionResult {
        texts.append(text)
        if delay > .zero { await Task { [delay] in try? await Task.sleep(for: delay) }.value }
        look()
        return result
    }
    private func look() {
        lastPlace = TypingPlace(appName: "app \(looks)", isPrivate: looks < privacy.count && privacy[looks])
        looks += 1
    }
}

@MainActor
struct DictationSessionTests {
    private let recorder = FakeRecorder()
    private let inserter = FakeInserter()

    private func session(
        _ listener: Listener,
        tiny: FakeEngine,
        qwen: any SpeechEngine = FakeEngine("qwen"),
        cohere: any SpeechEngine = FakeEngine("cohere"),
        recorder: FakeRecorder? = nil,
        patience: Duration = .milliseconds(80),
        keepsLastFor: Duration = .seconds(60)
    ) -> DictationSession {
        DictationSession(
            recorder: recorder ?? self.recorder, tinyASR: tiny, large: [.qwenCleo: qwen, .cohere: cohere], inserter: inserter, patience: patience,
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

    @Test func theRecordingLengthAndTheWaitAreReported() async throws {
        var written: [WrittenDictation] = []
        let session = session(.tinyASR, tiny: FakeEngine("tiny", delay: .milliseconds(60)))
        session.onWrite = { written.append($0) }
        session.begin()
        try await Task.sleep(for: .milliseconds(120))
        session.finish()
        await session.waitUntilDone()
        let one = try #require(written.first)
        #expect(one.speakingTime == 2 / Double(Audio.sampleRate))
        #expect(one.waitingTime >= 0.06)
    }

    @Test func aRetryAddsBothWaitsButNotThePauseBetweenThem() async throws {
        var written: [WrittenDictation] = []
        let session = session(.tinyASR, tiny: FakeEngine("tiny", delay: .milliseconds(200)))
        session.onWrite = { written.append($0) }
        session.begin()
        let released = SuspendingClock.now
        session.finish()
        while await recorder.stops == 0 { try await Task.sleep(for: .milliseconds(2)) }
        try await Task.sleep(for: .milliseconds(100))
        session.cancel(offeringUndo: true)
        let cancelled = SuspendingClock.now
        try await Task.sleep(for: .milliseconds(300))
        let pause = cancelled.duration(to: .now)
        session.undo()
        await session.waitUntilDone()
        let all = released.duration(to: .now)
        let one = try #require(written.first)
        #expect(one.waitingTime >= 0.3)
        #expect(one.waitingTime <= (all - pause) / .seconds(1))
    }

    @Test func writesWhatQwenCleoHeard() async {
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["qwen"])
    }

    @Test func writesWhatCohereHeardAndRemembersIt() async {
        let session = session(.cohere, tiny: FakeEngine("tiny"))
        var written: [Listener] = []
        session.onWrite = { written.append($0.listener) }
        session.begin()
        #expect(session.listener == .cohere)
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["cohere"])
        #expect(written == [.cohere])
        session.retry()
        await session.waitUntilDone()
        #expect(session.lastText == "cohere")
        session.begin()
        session.cancel(offeringUndo: true)
        session.undo()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.written(.inserted, usedBackup: false)))
        #expect(written == [.cohere, .cohere])
    }

    @Test(arguments: [0, 1, 2])
    func tinyASRTakesOverFromCohere(kind: Int) async {
        let cohere = [FakeEngine(failing: ()), FakeEngine("late", delay: .seconds(5)), FakeEngine("")][kind]
        let session = session(.cohere, tiny: FakeEngine("tiny"), cohere: cohere)
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: true)))
    }

    @Test(arguments: [("تمام", SpokenLanguage.arabic), ("راجع الـ PR", .arabic), ("okay", .automatic)])
    func theQuickTextTellsCohereTheLanguage(quick: String, language: SpokenLanguage) async {
        let cohere = FakeEngine("cohere")
        let session = session(.cohere, tiny: FakeEngine(quick), cohere: cohere)
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(await cohere.languages == [language])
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
            recorder: recorder, tinyASR: FakeEngine("ابعت الميرج"), large: [.qwenCleo: FakeEngine(failing: ())], inserter: inserter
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
        let session = DictationSession(recorder: recorder, tinyASR: engine, large: [.qwenCleo: engine], inserter: inserter) {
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
        inserter.privacy = isPrivate
        let session = session(.tinyASR, tiny: FakeEngine("secret"))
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
        #expect(inserter.looks == (path == 2 ? 3 : 2))
        #expect(written.isEmpty == isPrivate.prefix(inserter.looks).contains(true))
    }

    @Test func aMicrophoneThatNeverStartedHasNothingToUndo() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), recorder: FakeRecorder(fails: true))
        session.begin()
        session.cancel(offeringUndo: true)
        session.undo()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.noSpeech))
    }

    @Test func aRefusedDictationCanBeRetriedIntoTheRightField() async {
        inserter.result = .refused
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        inserter.result = .inserted
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny", "tiny"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: false)))
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny", "tiny"])
    }

    @Test(arguments: [InsertionResult.unconfirmed, .pasted, .inserted])
    func whatMayHaveLandedIsNeverWrittenAgain(result: InsertionResult) async {
        inserter.result = result
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(session.phase == .finished(.written(result, usedBackup: false)))
        session.retry()
        await session.waitUntilDone()
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.refused, usedBackup: false)))
    }

    @Test(arguments: [InsertionResult.refused, .inserted, .unconfirmed])
    func oneRecordingIsHandedOverOnce(result: InsertionResult) async {
        inserter.result = result
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        var written: [WrittenDictation] = []
        session.onWrite = { written.append($0) }
        session.begin()
        session.finish()
        await session.waitUntilDone()
        session.retry()
        await session.waitUntilDone()
        #expect(written.map(\.text) == ["tiny"])
        #expect(written.first?.appName == "app 0")
    }

    @Test(arguments: [false, true])
    func aMicrophoneThatFailsToStartIsReportedAtOnce(handsFree: Bool) async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"), recorder: FakeRecorder(fails: true))
        var phases: [DictationSession.Phase] = []
        session.onPhase = { phases.append($0) }
        session.begin()
        if handsFree { session.lock() }
        await until { session.phase == .finished(.microphoneFailed) }
        #expect(phases == [.starting, .finished(.microphoneFailed)])
        session.finish()
        #expect(session.phase == .finished(.microphoneFailed))
    }

    @Test func aMicrophoneThatGoesAwayFinishesWithWhatWasSaid() async {
        let session = session(.tinyASR, tiny: FakeEngine("so far"))
        session.begin()
        session.lock()
        await until { await recorder.waiting == 1 }
        await recorder.interrupt()
        await until { !session.isBusy }
        #expect(inserter.texts == ["so far"])
        #expect(await recorder.stops == 1)
    }

    @Test func anInterruptionAfterTheEndChangesNothing() async {
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        await until { session.phase == .listening }
        session.cancel()
        await session.waitUntilDone()
        session.begin()
        await until { session.phase == .listening }
        await until { await recorder.waiting == 1 }
        session.cancel()
    }

    @Test(arguments: [false, true])
    func escActsAtOnceWhenTheListenerDoesNotStop(offeringUndo: Bool) async {
        let stuck = StuckEngine()
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"), qwen: stuck, patience: .seconds(60))
        session.begin()
        session.finish()
        await until { await stuck.calls == 1 }
        session.cancel(offeringUndo: offeringUndo)
        #expect(session.phase == (offeringUndo ? .finished(.cancelled) : .idle))
        #expect(session.begin())
        await until { session.phase == .listening }
        session.cancel()
        await session.waitUntilDone()
        #expect(inserter.texts.isEmpty)
        await stuck.letGo()
    }

    @Test func aListenerThatIgnoresTheTimeLimitIsLeftBehind() async {
        let stuck = StuckEngine()
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"), qwen: stuck)
        session.begin()
        session.finish()
        await until { !session.isBusy }
        #expect(inserter.texts == ["tiny"])
        #expect(session.phase == .finished(.written(.inserted, usedBackup: true)))
        await stuck.letGo()
    }

    @Test func escDuringTheInsertionDoesNotHideThatItWasWritten() async {
        inserter.delay = .milliseconds(80)
        let session = session(.tinyASR, tiny: FakeEngine("tiny"))
        session.begin()
        session.finish()
        await until { inserter.texts == ["tiny"] }
        session.cancel(offeringUndo: true)
        #expect(session.phase == .working)
        await session.waitUntilDone()
        #expect(session.phase == .finished(.written(.inserted, usedBackup: false)))
    }

    @Test func itIsKnownWhenTheListenerIsStillLoading() async {
        let stuck = StuckEngine()
        let session = session(.qwenCleo, tiny: FakeEngine("tiny"), qwen: stuck)
        #expect(!session.isListenerLoading)
        session.begin()
        #expect(session.isListenerLoading)
        await until { await stuck.preparing }
        await stuck.letGo()
        await until { !session.isListenerLoading }
        session.cancel()
        let small = self.session(.tinyASR, tiny: FakeEngine("tiny"), qwen: stuck)
        small.begin()
        #expect(!small.isListenerLoading)
        small.cancel()
    }
}

@MainActor
private func until(_ isTrue: () async -> Bool) async {
    let deadline = ContinuousClock.now + .seconds(20)
    while await !isTrue() {
        guard ContinuousClock.now < deadline else {
            Issue.record("took too long")
            return
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

private actor StuckEngine: SpeechEngine {
    private(set) var calls = 0
    private(set) var preparing = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isFree = false
    func prepare() async {
        preparing = true
        await wait()
    }
    func transcribe(_: [Float], language _: SpokenLanguage) async -> String {
        calls += 1
        await wait()
        return "too late"
    }
    func letGo() {
        isFree = true
        waiting.forEach { $0.resume() }
        waiting = []
    }
    private func wait() async {
        guard !isFree else { return }
        await withCheckedContinuation { waiting.append($0) }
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
