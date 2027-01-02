import EhkiCore
import Foundation
import Observation

@MainActor
@Observable
final class FirstRun {
    private(set) var flow = FirstRunFlow()
    private(set) var access = AccessibilityGuide()
    private(set) var isReplaying = false
    private(set) var isMicrophoneRefused = false
    private(set) var expectsMessage = false
    private var hasArrived = false
    private var wantsLanguage = false
    private var askedBefore = false
    @ObservationIgnored private var returning: Task<Void, Never>?
    @ObservationIgnored private unowned let model: AppModel
    @ObservationIgnored private(set) lazy var panel = AccessibilityPanel(model: model)

    init(model: AppModel) {
        self.model = model
    }

    var isShowing: Bool { !model.settings.finishedSetup || isReplaying || hasArrived }
    var isChoosingLanguage: Bool {
        isFresh && (wantsLanguage || !model.settings.choseLanguage)
    }
    var isChoosingLook: Bool { isFresh && !isChoosingLanguage && !model.settings.choseLook }
    var isChoosingICloud: Bool {
        isFresh && model.iCloud != nil && !isChoosingLanguage && !isChoosingLook && !model.settings.answeredICloud
    }
    private var isFresh: Bool { !model.settings.finishedSetup && !isReplaying && !hasArrived }
    var step: FirstRunFlow.Step { isReplaying ? .look : flow.step }
    var canGoOn: Bool { flow.canGoOn(canListen: model.canListen, canType: model.canType) }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func check(areKeysRunning: Bool) {
        let isRefused = !model.canListen && !model.place.canAskForMicrophone()
        if isMicrophoneRefused != isRefused { isMicrophoneRefused = isRefused }
        var flow = flow
        var access = access
        flow.check(canListen: model.canListen, canType: model.canType)
        let wasWaiting = access.isWaiting
        let isOnStep = !model.settings.finishedSetup && !isReplaying && flow.step == .accessibility && model.windows.main != nil
        let turnedOn = access.check(canType: model.canType, areKeysRunning: areKeysRunning, at: now)
        flow.follow(access.state, turnedOn: turnedOn)
        if self.flow != flow { self.flow = flow }
        if self.access != access { self.access = access }
        guard turnedOn, wasWaiting || isOnStep else { return }
        returning = Task { [weak model] in
            if wasWaiting { try? await Task.sleep(for: AccessibilityPanel.tickTime) }
            guard !Task.isCancelled else { return }
            model?.firstRun.comeBack()
        }
    }

    func askForAccessibility() {
        guard !model.canType else { return }
        returning?.cancel()
        access.wait(at: now)
        expectsMessage = !askedBefore && !model.settings.finishedSetup
        askedBefore = true
        panel.show(on: model.windows.main?.screen)
        model.windows.stepAside(model)
        if expectsMessage { model.place.askForAccessibility() } else { openAccessibilitySettings() }
    }

    func openAccessibilitySettings() {
        expectsMessage = false
        model.place.openPrivacy("Privacy_Accessibility")
    }

    func showInFinder() {
        model.place.showInFinder()
    }

    func help(_ help: AccessibilityGuide.Help) {
        access.show(help)
    }

    func comeBack() {
        model.windows.show(model, overOthers: true)
    }

    func windowOpened(at page: Page?) {
        returning?.cancel()
        access.stopWaiting()
        panel.hide()
        if page != nil { leave() }
    }

    func windowClosed() {
        leave()
    }

    func choose(_ language: InterfaceLanguage, running: String = AppLanguage.code) {
        wantsLanguage = false
        model.settings.interfaceLanguage = language
        if language.rawValue != running { model.place.reopen() }
    }

    func chooseLook() { model.settings.choseLook = true }

    func chooseLookAgain() { model.settings.choseLook = false }

    func answerICloud() { model.settings.answeredICloud = true }

    func chooseLanguageAgain() { wantsLanguage = true }

    func goOn() { flow.goOn(canListen: model.canListen, canType: model.canType) }

    func goBack() { flow.goBack() }

    func replay() {
        model.windows.show(model)
        hasArrived = false
        if model.settings.finishedSetup { isReplaying = true } else { flow.startOver() }
    }

    func hear(_ phase: DictationSession.Phase, inBox: Bool) {
        guard !model.settings.finishedSetup, !isReplaying else { return }
        flow.hear(phase, inBox: inBox)
        guard flow.trial == .arrived else { return }
        hasArrived = true
        model.settings.finishedSetup = true
    }

    func finish(at page: Page = .home) {
        model.settings.finishedSetup = true
        leave()
        model.navigation.go(to: page)
    }

    func seeListeners() {
        model.navigation.wantsListeners = true
        finish(at: .settings)
    }

    func leave() {
        isReplaying = false
        hasArrived = false
    }
}
