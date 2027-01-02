import EhkiCore
@testable import EhkiKeyboard
import Foundation
import Synchronization
import Testing

@MainActor
private final class FakeCapture: Capturing {
    var isReady = true
    var onAudio: (([Float]) -> Void)?
    var onEnded: (() -> Void)?
    var starts = 0
    var stops = 0
    var rebuilds = 0
    var refusals = 0
    var isSilent = false
    private(set) var isRunning = false

    func start() {
        starts += 1
        if refusals > 0 {
            refusals -= 1
            Task { onEnded?() }
            return
        }
        guard !isSilent else { return }
        isRunning = true
        Task { say() }
    }

    func say(_ seconds: Double = 0.1, loud: Float = 0.1) {
        onAudio?([Float](repeating: loud, count: Int(seconds * Double(Audio.sampleRate))))
    }

    func stop() {
        stops += 1
        isRunning = false
    }

    func rebuild() {
        rebuilds += 1
        isRunning = false
    }

    func breakOff() {
        isRunning = false
        onEnded?()
    }
}

private final class FakeListener: LiveListening {
    struct Inside {
        var text = "اعمل ميرج"
        var failsToLoad = false
        var failsToFinish = false
        var loadingTime = Duration.zero
        var finishingTime = Duration.zero
        var begun = 0
        var pushed = 0
        var dropped = 0
        var unloaded = 0
        var languages: [SpokenLanguage] = []
    }

    struct Broken: Error {}

    let inside = Mutex(Inside())

    func set(_ change: (inout Inside) -> Void) { inside.withLock { change(&$0) } }
    var now: Inside { inside.withLock { $0 } }

    func begin(_ language: SpokenLanguage) async throws {
        try? await Task.sleep(for: now.loadingTime)
        if now.failsToLoad { throw Broken() }
        set {
            $0.begun += 1
            $0.pushed = 0
            $0.languages.append(language)
        }
    }

    func push(_ samples: [Float]) { set { $0.pushed += samples.count } }

    func finish() async throws -> String {
        try? await Task.sleep(for: now.finishingTime)
        if now.failsToFinish { throw Broken() }
        return now.text
    }

    func drop() async { set { $0.dropped += 1 } }
    func unload() async { set { $0.unloaded += 1 } }
}

@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SpeakFlowTests {
    private let capture = FakeCapture()
    private let listener = FakeListener()
    private let flow: SpeakFlow
    private final class Seen {
        var inserted: [String] = []
        var said: [SaidInKeyboard] = []
        var offers: [SaidInKeyboard?] = []
        var buzzes = 0
        var field = Field(document: UUID(), changes: 0)
        var memory: Double? = 60
    }

    private let seen = Seen()

    init() {
        var limits = SpeakFlow.Limits()
        limits.start = .milliseconds(120)
        limits.page = .milliseconds(120)
        limits.longest = 2
        flow = SpeakFlow(capture: capture, listener: listener, limits: limits)
        flow.insert = { [seen] in seen.inserted.append($0) }
        flow.field = { [seen] in seen.field }
        flow.onSaid = { [seen] in seen.said.append($0) }
        flow.onOffer = { [seen] in seen.offers.append($0) }
        flow.onHeardFirst = { [seen] in seen.buzzes += 1 }
        flow.freeMemory = { [seen] in seen.memory }
    }

    private func speak(fullAccess: Bool = true, microphone: Bool = true) {
        flow.speak(.arabic, hasFullAccess: fullAccess, hasMicrophone: microphone) {
            Cleanup(words: WordList(own: [Word(written: "merge", heard: ["ميرج"])], builtIn: []))
        }
    }

    private func wait(for phase: SpeakFlow.Phase) async {
        while flow.phase != phase { try? await Task.sleep(for: .milliseconds(5)) }
        await flow.waitUntilDone()
    }

    @Test func whatIsSaidIsCleanedAndWrittenInPlace() async {
        speak()
        #expect(flow.phase == .starting && flow.isBusy)
        await wait(for: .listening)
        #expect(seen.buzzes == 1 && flow.level > 0)
        flow.finish()
        #expect(flow.phase == .writing)
        await wait(for: .ready)
        #expect(seen.inserted == ["اعمل merge"])
        #expect(seen.said.map(\.heard) == ["اعمل ميرج"] && seen.said.first.map { abs($0.speakingTime - 0.1) < 0.001 } == true)
        #expect(flow.offer == nil && seen.offers.isEmpty && capture.rebuilds == 0)
    }

    @Test func soundHeardBeforeTheListenerIsReadyIsNotLost() async {
        listener.set { $0.loadingTime = .milliseconds(80) }
        speak()
        await wait(for: .listening)
        capture.say(0.2)
        #expect(listener.now.pushed == 0)
        flow.finish()
        await wait(for: .ready)
        #expect(listener.now.pushed == 4_800 && seen.inserted.count == 1)
    }

    @Test func aFailedStartIsTriedAgainWithANewPage() async {
        capture.refusals = 1
        speak()
        await wait(for: .listening)
        #expect(capture.starts == 2 && capture.rebuilds == 1 && seen.buzzes == 1)
    }

    @Test func aSilentStartIsAFailureAndTheSecondOneAsksToOpenEhki() async {
        capture.isSilent = true
        speak()
        await wait(for: .failed(.cannotStart))
        #expect(capture.starts == 2 && capture.rebuilds == 2 && listener.now.dropped == 1 && !capture.isRunning)
        capture.isSilent = false
        speak()
        await wait(for: .listening)
    }

    @Test func aPageThatNeverLoadsIsRebuiltThenGivenUp() async {
        capture.isReady = false
        speak()
        await wait(for: .failed(.cannotStart))
        #expect(capture.starts == 0 && capture.rebuilds == 2)
    }

    @Test func withoutTheRightsNothingStarts() {
        speak(fullAccess: false)
        #expect(flow.phase == .failed(.needsFullAccess))
        speak(microphone: false)
        #expect(flow.phase == .failed(.needsMicrophone))
        #expect(capture.starts == 0 && listener.now.begun == 0)
    }

    @Test func cancelWritesNothing() async {
        speak()
        await wait(for: .listening)
        flow.cancel()
        #expect(flow.phase == .ready && !capture.isRunning)
        await flow.waitUntilDone()
        #expect(seen.inserted.isEmpty && seen.said.isEmpty && listener.now.dropped == 1)
    }

    @Test func cancelWhileWritingWritesNothing() async throws {
        listener.set { $0.finishingTime = .milliseconds(60) }
        speak()
        await wait(for: .listening)
        flow.finish()
        flow.cancel()
        await flow.waitUntilDone()
        #expect(flow.phase == .ready && seen.inserted.isEmpty && seen.said.isEmpty)
        listener.set { $0.finishingTime = .zero }
        speak()
        await wait(for: .listening)
        flow.finish()
        await wait(for: .ready)
        #expect(seen.inserted.count == 1)
    }

    @Test func anotherFieldNeverGetsTheText() async {
        listener.set { $0.finishingTime = .milliseconds(40) }
        speak()
        await wait(for: .listening)
        flow.finish()
        seen.field = Field(document: UUID(), changes: 1)
        await wait(for: .ready)
        #expect(seen.inserted.isEmpty && flow.offer?.text == "اعمل merge" && seen.offers.count == 1)
        flow.takeOffer()
        #expect(seen.inserted == ["اعمل merge"] && flow.offer == nil && seen.offers.last == .some(nil))
        flow.takeOffer()
        #expect(seen.inserted.count == 1)
    }

    @Test func aFieldWithoutANameIsComparedByWhatChanged() {
        #expect(Field(document: nil, changes: 2) == Field(document: nil, changes: 2))
        #expect(Field(document: nil, changes: 2) != Field(document: nil, changes: 3))
        let same = UUID()
        #expect(Field(document: same, changes: 2) == Field(document: same, changes: 9))
        #expect(Field(document: same, changes: 2) != Field(document: nil, changes: 2))
    }

    @Test func aKeyboardThatGoesAwayKeepsTheText() async {
        speak()
        await wait(for: .listening)
        flow.hide()
        await wait(for: .ready)
        #expect(seen.inserted.isEmpty && flow.offer != nil && seen.said.count == 1)
        flow.appear(with: nil)
        #expect(seen.inserted.isEmpty && flow.offer != nil)
        flow.dismissOffer()
        #expect(flow.offer == nil && seen.offers.last == .some(nil))
    }

    @Test func aKeyboardThatGoesAwayBeforeHearingStops() async {
        capture.isSilent = true
        speak()
        flow.hide()
        #expect(flow.phase == .ready)
        try? await Task.sleep(for: .milliseconds(300))
        #expect(flow.phase == .ready && capture.starts <= 1)
    }

    @Test func textKeptByAnEarlierKeyboardIsOffered() {
        let kept = SaidInKeyboard(text: "من قبل", heard: "من قبل", speakingTime: 1, waitingTime: 0)
        flow.appear(with: kept)
        #expect(flow.offer == kept && seen.inserted.isEmpty)
    }

    @Test func aBrokenMicrophoneStillWritesWhatWasHeard() async {
        speak()
        await wait(for: .listening)
        capture.breakOff()
        await wait(for: .ready)
        #expect(seen.inserted == ["اعمل merge"] && capture.rebuilds == 1)
    }

    @Test func littleMemoryOrALongTimeEndsIt() async {
        speak()
        await wait(for: .listening)
        seen.memory = 12
        capture.say()
        await wait(for: .ready)
        #expect(seen.inserted.count == 1)
        seen.memory = 60
        speak()
        await wait(for: .listening)
        capture.say(2)
        await wait(for: .ready)
        #expect(seen.inserted.count == 2)
        flow.memoryIsLow()
        while listener.now.unloaded == 0 { try? await Task.sleep(for: .milliseconds(5)) }
    }

    @Test func silenceAndBrokenListenersAreSaid() async {
        listener.set { $0.text = "  " }
        speak()
        await wait(for: .listening)
        flow.finish()
        await wait(for: .failed(.nothingHeard))
        listener.set { $0.failsToFinish = true }
        speak()
        await wait(for: .listening)
        flow.finish()
        await wait(for: .failed(.listenerFailed))
        listener.set { $0.failsToLoad = true }
        speak()
        await wait(for: .failed(.listenerFailed))
        #expect(seen.inserted.isEmpty && !capture.isRunning)
        flow.dismissProblem()
        #expect(flow.phase == .ready)
    }
}
