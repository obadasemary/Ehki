import AppKit
@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import SwiftUI
import Testing

private actor Microphone: Recording {
    func start() {}
    func stop() -> [Float] { [0.1] }
}

private actor Listener: SpeechEngine {
    let text: String
    init(_ text: String) { self.text = text }
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { text }
}

@MainActor
private final class Inserter: Inserting {
    var lastPlace = TypingPlace(appBundleID: Bundle.main.bundleIdentifier)
    func rememberTarget() {}
    func insert(_: String) -> InsertionResult { .inserted }
}

@MainActor
private final class Mac {
    var canListen = false
    var canType = false
    var areKeysRunning = true
    var canAskForMicrophone = true
    var calls: [String] = []
}

@MainActor
final class FirstRunTests {
    private let mac = Mac()
    private let inserter = Inserter()
    private var models: [AppModel] = []
    private let suite = "ehki.tests.\(UUID().uuidString)"

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private func model(listen: Bool, type: Bool, keys: Bool = true, finished: Bool = false, hears text: String = "hello") -> AppModel {
        _ = NSApplication.shared
        (mac.canListen, mac.canType, mac.areKeysRunning) = (listen, type, keys)
        let defaults = UserDefaults(suiteName: suite)!
        if finished { defaults.set(true, forKey: "finishedSetup") }
        let library = MemoryLibrary()
        let mac = mac
        var place = Place(
            folder: URL.temporaryDirectory.appending(path: suite), defaults: defaults, listensToKeys: false, openLibrary: { library },
            setLibraryAside: {}, canListen: { mac.canListen }, canType: { mac.canType }, microphones: { [] }, defaultMicrophone: { nil },
            makeRecorder: { _, _ in Microphone() }, makeMeter: { _, _ in Microphone() }
        )
        place.areKeysRunning = { mac.areKeysRunning }
        place.canAskForMicrophone = { mac.canAskForMicrophone }
        place.askForMicrophone = { mac.calls.append("ask microphone") }
        place.askForAccessibility = { mac.calls.append("ask accessibility") }
        place.openPrivacy = { mac.calls.append($0) }
        place.showInFinder = { mac.calls.append("finder") }
        place.reopen = { mac.calls.append("reopen") }
        place.present = { _, _, overOthers in mac.calls.append(overOthers ? "window over others" : "window") }
        place.hide = { _ in mac.calls.append("hide window") }
        place.float = { _ in mac.calls.append("panel") }
        let model = AppModel(place: place, inserter: inserter, tinyASR: Listener(text), keyboardIsLocked: { false }, isPressed: { _ in true })
        models.append(model)
        model.checkPermissions()
        return model
    }

    private func until(_ isTrue: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while !isTrue() {
            guard ContinuousClock.now < deadline else {
                Issue.record("took too long")
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    private func dictate(_ model: AppModel) async {
        model.receive(.holdDown(model.settings.speakingKeys[0]), at: 1)
        await until { model.session.phase == .listening }
        model.receive(.holdUp, at: 3)
        await until { !model.session.isBusy }
    }

    @Test(arguments: [(false, false), (true, false), (true, true)])
    func someoneWhoFinishedTheOldOneNeverSeesIt(listen: Bool, type: Bool) {
        #expect(!model(listen: listen, type: type, finished: true).firstRun.isShowing)
    }

    @Test func someoneWithBothPermissionsGoesToTheLastStep() {
        let model = model(listen: true, type: true)
        #expect(model.firstRun.isShowing)
        #expect(model.firstRun.step == .tryIt)
    }

    @Test func theLanguageComesBeforeAnythingElse() {
        let model = model(listen: false, type: false)
        #expect(model.firstRun.isChoosingLanguage)
        model.firstRun.choose(.english, running: "en")
        #expect(!model.firstRun.isChoosingLanguage)
        #expect(model.firstRun.step == .look)
        #expect(!mac.calls.contains("reopen"))
    }

    @Test func theLookComesAfterTheLanguageAndIsAskedOnce() {
        let first = model(listen: false, type: false)
        #expect(!first.firstRun.isChoosingLook)
        first.firstRun.choose(.english, running: "en")
        #expect(first.firstRun.isChoosingLook)
        first.firstRun.chooseLanguageAgain()
        #expect(first.firstRun.isChoosingLanguage && !first.firstRun.isChoosingLook)
        first.firstRun.choose(.english, running: "en")
        first.settings.theme = .sand
        first.firstRun.chooseLook()
        #expect(!first.firstRun.isChoosingLook && first.firstRun.step == .look)
        let second = model(listen: false, type: false)
        #expect(!second.firstRun.isChoosingLook)
        #expect(second.settings.theme == .sand)
        #expect(!model(listen: true, type: true, finished: true).firstRun.isChoosingLook)
    }

    @Test func anotherLanguageReopensEhkiAndIsNotAskedAgain() {
        let first = model(listen: false, type: false)
        first.firstRun.choose(.arabic, running: "en")
        #expect(mac.calls.filter { $0 == "reopen" }.count == 1)
        #expect(UserDefaults(suiteName: suite)?.stringArray(forKey: "AppleLanguages") == ["ar"])
        let second = model(listen: false, type: false)
        #expect(!second.firstRun.isChoosingLanguage)
        #expect(second.settings.interfaceLanguage == .arabic)
        second.firstRun.chooseLanguageAgain()
        #expect(second.firstRun.isChoosingLanguage)
        second.firstRun.choose(.arabic, running: "ar")
        #expect(!second.firstRun.isChoosingLanguage)
        #expect(mac.calls.filter { $0 == "reopen" }.count == 1)
    }

    @Test func someoneWhoFinishedIsNotAskedForALanguage() {
        let model = model(listen: true, type: true, finished: true)
        #expect(!model.firstRun.isChoosingLanguage)
        model.firstRun.replay()
        #expect(!model.firstRun.isChoosingLanguage)
    }

    @Test func askingOpensOneWindowAndHidesEhkis() {
        let model = model(listen: true, type: false)
        model.windows.show(model)
        mac.calls = []
        model.askForAccessibility()
        #expect(mac.calls == ["panel", "hide window", "ask accessibility"])
        #expect(model.firstRun.access.state == .waiting(nil))
        mac.calls = []
        model.firstRun.openAccessibilitySettings()
        #expect(mac.calls == ["Privacy_Accessibility"])
    }

    @Test func askingAgainGoesStraightToSettings() {
        let model = model(listen: true, type: false)
        model.askForAccessibility()
        model.firstRun.comeBack()
        #expect(model.firstRun.access.state == .notAllowed)
        #expect(model.firstRun.panel.panel == nil)
        mac.calls = []
        model.askForAccessibility()
        #expect(mac.calls == ["panel", "hide window", "Privacy_Accessibility"])
    }

    @Test func thePanelStaysVisibleWithoutTheKeyboard() throws {
        let model = model(listen: true, type: false)
        model.askForAccessibility()
        let panel = try #require(model.firstRun.panel.panel)
        #expect(!panel.canBecomeKey && !panel.canBecomeMain && !panel.hidesOnDeactivate)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.level > .normal)
        #expect(panel.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .fullScreenAuxiliary]))
    }

    @Test func thePanelIsPlacedInsideTheScreen() throws {
        let screen = CGRect(x: 0, y: 70, width: 1280, height: 700)
        for height in [200.0, 320, 690] {
            #expect(screen.contains(AccessibilityPanel.frame(of: CGSize(width: 330, height: height), in: screen)))
        }
        let model = model(listen: true, type: false)
        model.askForAccessibility()
        let frame = try #require(model.firstRun.panel.panel?.frame)
        #expect(frame.width == AccessibilityPanelView.width && frame.height > 200)
        if let area = NSScreen.main?.visibleFrame { #expect(area.contains(frame)) }
    }

    @Test func theSwitchBringsEhkiBackOnTheLastStep() async {
        let model = model(listen: true, type: false)
        model.askForAccessibility()
        mac.calls = []
        mac.canType = true
        model.checkPermissions()
        #expect(model.firstRun.step == .tryIt)
        #expect(model.firstRun.panel.panel != nil)
        await until { !mac.calls.isEmpty }
        #expect(mac.calls == ["window over others"])
        #expect(model.firstRun.panel.panel == nil)
    }

    @Test func theSwitchAlsoBringsEhkiBackAfterThePanelWasClosed() async {
        let model = model(listen: true, type: false)
        model.askForAccessibility()
        #expect(model.firstRun.panel.windowShouldClose(NSWindow()) == false)
        mac.calls = []
        mac.canType = true
        model.checkPermissions()
        await until { !mac.calls.isEmpty }
        #expect(mac.calls == ["window over others"])
        #expect(model.firstRun.step == .tryIt)
    }

    @Test func ehkiStaysQuietWhenNobodyIsWaiting() async {
        let model = model(listen: true, type: false, finished: true)
        mac.canType = true
        model.checkPermissions()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(mac.calls.isEmpty)
    }

    @Test func homeOpensTheSamePanelAndReturnsHome() async {
        let model = model(listen: true, type: false, finished: true)
        model.askForAccessibility()
        #expect(mac.calls == ["panel", "Privacy_Accessibility"])
        mac.canType = true
        model.checkPermissions()
        await until { mac.calls.last == "window over others" }
        #expect(!model.firstRun.isShowing)
        #expect(model.navigation.page == .home)
    }

    @Test func keysThatDoNotStartAreReported() async {
        let model = model(listen: true, type: false, keys: false)
        model.askForAccessibility()
        mac.canType = true
        for _ in 0..<3 { model.checkPermissions() }
        #expect(model.firstRun.access.state == .keysFailed)
        #expect(model.firstRun.step == .accessibility)
        await until { mac.calls.last == "window over others" }
        mac.areKeysRunning = true
        model.checkPermissions()
        #expect(model.firstRun.step == .tryIt)
    }

    @Test func aRefusedMicrophoneOpensItsSettings() async {
        let model = model(listen: false, type: false)
        #expect(!model.firstRun.isMicrophoneRefused)
        model.askForMicrophone()
        await until { mac.calls == ["ask microphone"] }
        mac.canAskForMicrophone = false
        model.checkPermissions()
        #expect(model.firstRun.isMicrophoneRefused)
        model.askForMicrophone()
        #expect(mac.calls == ["ask microphone", "Privacy_Microphone"])
    }

    @Test func aRealDictationFinishesAndIsRemembered() async {
        let model = model(listen: true, type: true)
        #expect(!model.settings.finishedSetup)
        await dictate(model)
        #expect(model.firstRun.flow.trial == .arrived)
        #expect(model.firstRun.isShowing)
        #expect(AppSettings(defaults: UserDefaults(suiteName: suite)!).finishedSetup)
        model.firstRun.finish()
        #expect(!model.firstRun.isShowing)
    }

    @Test func closingTheWindowAfterItWorkedDoesNotBringItBack() async {
        let model = model(listen: true, type: true)
        await dictate(model)
        model.firstRun.windowClosed()
        #expect(!model.firstRun.isShowing)
    }

    @Test func textInAnotherAppDoesNotFinish() async {
        let model = model(listen: true, type: true)
        inserter.lastPlace = TypingPlace(appName: "Notes", appBundleID: "com.apple.Notes")
        await dictate(model)
        #expect(model.firstRun.flow.trial == .missedTheBox)
        #expect(!model.settings.finishedSetup)
    }

    @Test func silenceIsSaidAndCanBeSkipped() async {
        let model = model(listen: true, type: true, hears: "")
        await dictate(model)
        #expect(model.firstRun.flow.trial == .heardNothing)
        #expect(model.firstRun.isShowing)
        model.firstRun.finish()
        #expect(model.settings.finishedSetup && !model.firstRun.isShowing)
    }

    @Test func theLookIsReplayedWithoutStartingSetupAgain() {
        let model = model(listen: true, type: true, finished: true)
        model.firstRun.replay()
        #expect(model.firstRun.isShowing && model.firstRun.step == .look)
        #expect(model.settings.finishedSetup)
        model.firstRun.leave()
        #expect(!model.firstRun.isShowing)
        model.firstRun.replay()
        model.windows.show(model, .settings)
        #expect(!model.firstRun.isShowing && model.navigation.page == .settings)
    }

    @Test func theIntroductionAsksForNothingAndOpensNothing() {
        let model = model(listen: false, type: false)
        #expect(model.firstRun.step == .look)
        let view = NSHostingView(rootView: FirstRunPage(model: model).themed(model.settings))
        view.frame = NSRect(x: 0, y: 0, width: 800, height: 680)
        view.layoutSubtreeIfNeeded()
        #expect(mac.calls.isEmpty)
        #expect(!model.settings.finishedSetup)
    }

    @Test func replayingDuringSetupGoesToItsFirstStep() {
        let model = model(listen: true, type: false)
        model.firstRun.replay()
        #expect(model.firstRun.step == .look && !model.firstRun.isReplaying)
    }

    @Test func listenersOpenFromTheEnd() {
        let model = model(listen: true, type: true)
        model.firstRun.seeListeners()
        #expect(model.navigation.page == .settings && model.navigation.wantsListeners)
        #expect(!model.firstRun.isShowing)
    }

    @Test func reopeningWaitsForEhkiToQuit() throws {
        let app = URL(filePath: "/Applications/An App.app")
        let process = Reopening.process(after: 42, app: app)
        #expect(process.arguments?.suffix(2) == ["42", app.path])
    }
}
