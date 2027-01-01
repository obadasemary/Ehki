import AppKit
@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import Testing

private actor Microphone: Recording {
    private(set) var starts = 0
    private(set) var stops = 0
    private let fails: Bool
    init(fails: Bool) { self.fails = fails }
    func start() throws {
        starts += 1
        if fails { throw CancellationError() }
    }
    func stop() -> [Float] {
        stops += 1
        return [0.1]
    }
}

private actor Listener: SpeechEngine {
    var isSlow = false
    func prepare() {}
    func slowDown() { isSlow = true }
    func transcribe(_: [Float], language _: SpokenLanguage) async -> String {
        if isSlow { try? await Task.sleep(for: .milliseconds(250)) }
        return "hello"
    }
}

@MainActor
private final class Inserter: Inserting {
    let lastPlace = TypingPlace(appName: "Notes")
    var texts: [String] = []
    var waits = 0
    func rememberTarget() {}
    func insert(_ text: String) -> InsertionResult {
        texts.append(text)
        return .pasted
    }
    func waitUntilDone() { waits += 1 }
}

@MainActor
final class DictationControlTests {
    private let listener = Listener()
    private let inserter = Inserter()
    private let library = MemoryLibrary()
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private var isLocked = false

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private func model(_ microphone: Microphone, longest: Duration = .seconds(60), isPressed: Bool = true) -> AppModel {
        let library = library
        let place = Place(
            folder: URL.temporaryDirectory.appending(path: suite), defaults: UserDefaults(suiteName: suite)!, listensToKeys: false,
            openLibrary: { library }, setLibraryAside: {}, canListen: { true }, canType: { false }, microphones: { [] },
            defaultMicrophone: { nil }, makeRecorder: { _, _ in microphone }, makeMeter: { _, _ in microphone }
        )
        let model = AppModel(
            place: place, inserter: inserter, tinyASR: listener, longestDictation: longest, keyboardIsLocked: { [unowned self] in isLocked },
            isPressed: { _ in isPressed }
        )
        model.checkPermissions()
        return model
    }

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

    @Test func changingTheKeyEndsHandsFree() async {
        let microphone = Microphone(fails: false)
        let model = model(microphone)
        model.toggleFromMenu()
        await until { model.session.phase == .listening }
        model.choose([.rightCommand])
        await until { !model.session.isBusy }
        #expect(await microphone.stops == 1)
        #expect(inserter.texts == ["hello"])
        model.receive(.holdDown, at: 10)
        #expect(model.session.isListening)
        model.receive(.holdUp, at: 12)
        await until { !model.session.isBusy }
    }

    @Test(arguments: [false, true])
    func theLimitEndsTheSession(handsFree: Bool) async {
        let microphone = Microphone(fails: false)
        let model = model(microphone, longest: .milliseconds(80))
        if handsFree { model.toggleFromMenu() } else { model.receive(.holdDown, at: 1) }
        await until { inserter.texts == ["hello"] }
        #expect(await microphone.stops == 1)
        model.receive(.holdUp, at: 2)
        model.receive(.holdDown, at: 3)
        #expect(model.session.isListening)
        model.cancel()
    }

    @Test func aLostReleaseEndsTheHold() async {
        let microphone = Microphone(fails: false)
        let model = model(microphone, isPressed: false)
        let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | HoldKeyChoice.rightOption.flag)
        _ = model.keys.receive(.flagsChanged, code: 61, flags: down)
        await until { model.session.phase == .listening }
        try? await Task.sleep(for: .milliseconds(350))
        _ = model.keys.receive(.tapDisabledByTimeout, code: 0, flags: [])
        await until { inserter.texts == ["hello"] }
        #expect(await microphone.stops == 1)
    }

    @Test func aDeadMicrophoneLeavesTheKeyReady() async {
        let microphone = Microphone(fails: true)
        let model = model(microphone)
        model.toggleFromMenu()
        await until { model.session.phase == .finished(.microphoneFailed) }
        model.receive(.holdDown, at: 1)
        #expect(model.session.phase == .starting)
        await until { model.session.phase == .finished(.microphoneFailed) }
        model.receive(.holdUp, at: 2)
        #expect(await microphone.starts == 2)
    }

    private let left = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | HoldKeyChoice.leftOption.flag)

    @Test func aShortcutWithLeftOptionNeverStartsTheMicrophone() async {
        let microphone = Microphone(fails: false)
        let model = model(microphone)
        _ = model.keys.receive(.flagsChanged, code: 58, flags: left)
        _ = model.keys.receive(.keyDown, code: 123, flags: left)
        _ = model.keys.receive(.flagsChanged, code: 58, flags: [])
        try? await Task.sleep(for: .milliseconds(300))
        #expect(await microphone.starts == 0)
        #expect(!model.session.isBusy)
    }

    @Test func holdingLeftOptionListensAndReleaseWrites() async {
        let model = model(Microphone(fails: false))
        _ = model.keys.receive(.flagsChanged, code: 58, flags: left)
        await until { model.session.phase == .listening }
        model.session.dismiss()
        try? await Task.sleep(for: .milliseconds(200))
        _ = model.keys.receive(.flagsChanged, code: 58, flags: [])
        await until { inserter.texts == ["hello"] }
    }

    @Test func holdingAgainWhileTheLastResultShowsStillEnds() async {
        let microphone = Microphone(fails: false)
        let model = model(microphone)
        model.receive(.holdDown, at: 1)
        model.receive(.holdUp, at: 2)
        await until { inserter.texts.count == 1 }
        _ = model.keys.receive(.flagsChanged, code: 58, flags: left)
        await until { model.keys.held == .leftOption }
        try? await Task.sleep(for: .milliseconds(30))
        model.session.dismiss()
        await until { model.session.phase == .listening }
        try? await Task.sleep(for: .milliseconds(250))
        _ = model.keys.receive(.flagsChanged, code: 58, flags: [])
        await until { inserter.texts.count == 2 }
        #expect(await microphone.stops == 2)
    }

    @Test func aQuickPressExplainsItself() async {
        let model = model(Microphone(fails: false))
        model.receive(.holdDown, at: 1)
        model.receive(.holdUp, at: 1.1)
        #expect(!model.isHinting)
        await until { model.isHinting }
        model.receive(.holdDown, at: 5)
        #expect(!model.isHinting && model.session.isListening)
        model.cancel()
    }

    @Test func onePressStartsAndOneStops() async {
        let model = model(Microphone(fails: false))
        model.choose(.press)
        model.receive(.holdDown, at: 1)
        #expect(!model.session.isBusy)
        model.receive(.holdUp, at: 1.1)
        await until { model.session.phase == .listening }
        #expect(model.session.isHandsFree)
        model.receive(.holdDown, at: 4)
        await until { inserter.texts == ["hello"] }
    }

    @Test func aDoubleTapStillStaysOn() async {
        let model = model(Microphone(fails: false))
        for (key, time) in [(KeyMonitor.Key.holdDown, 1.0), (.holdUp, 1.1), (.holdDown, 1.3), (.holdUp, 1.4)] { model.receive(key, at: time) }
        #expect(model.session.isListening && model.session.isHandsFree)
        #expect(model.keys.takesEscape)
        model.receive(.escape, at: 2)
        #expect(model.session.phase == .finished(.cancelled))
        #expect(!model.keys.takesEscape)
    }

    @Test func speakingWhileItWritesIsAnsweredWithNotListening() async {
        await listener.slowDown()
        let model = model(Microphone(fails: false))
        model.receive(.holdDown, at: 1)
        model.receive(.holdUp, at: 2)
        #expect(!model.isPressIgnored)
        model.receive(.holdDown, at: 2.1)
        #expect(model.isPressIgnored)
        await until { !model.session.isBusy }
        #expect(model.isPressIgnored)
        model.receive(.holdUp, at: 3)
        await until { !model.isPressIgnored }
        #expect(inserter.texts == ["hello"])
    }

    @Test func aBlockedKeyboardIsKnownAndAMissedReleaseIsFound() async {
        let model = model(Microphone(fails: false), isPressed: false)
        let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | HoldKeyChoice.rightOption.flag)
        _ = model.keys.receive(.flagsChanged, code: 61, flags: down)
        await until { model.session.phase == .listening }
        #expect(!model.isKeyboardBlocked)
        try? await Task.sleep(for: .milliseconds(350))
        isLocked = true
        model.checkKeyboard()
        #expect(model.isKeyboardBlocked)
        await until { inserter.texts == ["hello"] }
    }

    @Test func quittingKeepsWhatWasSaid() async {
        let microphone = Microphone(fails: false)
        let model = model(microphone)
        model.history.start()
        model.toggleFromMenu()
        await until { model.session.phase == .listening }
        await model.finishBeforeQuitting()
        #expect(await microphone.stops == 1)
        #expect(inserter.texts == ["hello"])
        #expect(inserter.waits == 1)
        #expect(await library.dictations(matching: "", before: nil, limit: 5).map(\.text) == ["hello"])
        model.receive(.holdDown, at: 1)
        #expect(!model.session.isBusy)
    }

    @Test func qwenCleoStaysLoadedOnlyWhileItIsTheListener() {
        let model = model(Microphone(fails: false))
        #expect(!model.wantsQwenCleoLoaded)
        model.settings.keepsQwenCleoLoaded = true
        #expect(!model.wantsQwenCleoLoaded)
    }
}
