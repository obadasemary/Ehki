import Observation

@MainActor
@Observable
final class FirstRun {
    enum Step: Int, CaseIterable {
        case language
        case look
        case iCloud
        case microphone
        case keyboard
        case practice
    }

    private(set) var wantsLanguage = false
    private(set) var later = Step.microphone
    @ObservationIgnored private unowned let model: AppModel

    init(model: AppModel) { self.model = model }

    var isShowing: Bool { !model.settings.finishedSetup }

    var step: Step {
        if wantsLanguage || !model.settings.choseLanguage { return .language }
        if !model.settings.choseLook { return .look }
        if model.iCloud != nil, !model.settings.answeredICloud { return .iCloud }
        return later
    }

    func choose(_ language: InterfaceLanguage) {
        wantsLanguage = false
        model.settings.interfaceLanguage = language
    }

    func chooseLook() { model.settings.choseLook = true }
    func chooseLookAgain() { model.settings.choseLook = false }
    func answerICloud() { model.settings.answeredICloud = true }
    func chooseLanguageAgain() { wantsLanguage = true }

    func goOn() {
        switch later {
        case .microphone: later = .keyboard
        case .keyboard: later = .practice
        default: model.settings.finishedSetup = true
        }
    }

    func goBack() {
        switch later {
        case .practice: later = .keyboard
        case .keyboard: later = .microphone
        default: model.iCloud == nil ? chooseLookAgain() : (model.settings.answeredICloud = false)
        }
    }

    func show(_ step: Step) { later = step }
}
