#if os(macOS)
import AppKit
#endif
import EhkiCore
import EhkiTranslation
import Foundation
import Observation

@MainActor
@Observable
final class Translation {
    let accounts: [TranslationAccount]
    var isOn: Bool { didSet { defaults.set(isOn, forKey: "translatesToEnglish") } }
    private(set) var chosenID: TranslatorID { didSet { defaults.set(chosenID.rawValue, forKey: "translator") } }
    private(set) var asked: TranslatorID?

    private let defaults: UserDefaults

    init(ways: [TranslatorID: TranslationWay], updates: [TranslatorID: any ProgramUpdating] = [:], defaults: UserDefaults, open: @escaping @Sendable (URL) async -> Void) {
        self.defaults = defaults
        let accounts = TranslatorID.allCases.compactMap { id in
            ways[id].map { TranslationAccount(id, way: $0, updater: updates[id], defaults: defaults, open: open) }
        }
        self.accounts = accounts
        isOn = defaults.bool(forKey: "translatesToEnglish")
        let saved = defaults.string(forKey: "translator").flatMap(TranslatorID.init)
        chosenID = accounts.first { $0.id == saved }?.id ?? accounts[0].id
        for account in accounts { account.onChange = { [weak self] in self?.changed($0) } }
    }

    func account(_ id: TranslatorID) -> TranslationAccount? { accounts.first { $0.id == id } }

    var chosen: TranslationAccount { account(chosenID) ?? accounts[0] }
    var ready: [TranslationAccount] { accounts.filter(\.isReady) }
    var choices: [TranslationAccount] { accounts.filter { $0.isReady || $0.id == chosenID } }
    var writesEnglish: Bool { isOn && chosen.mayTranslate }
    var namedInPill: String { (asked ?? chosenID).name }

    func start() async {
        for account in accounts { await account.start() }
    }

    func choose(_ id: TranslatorID) {
        guard account(id)?.isReady == true else { return }
        chosenID = id
    }

    func cancelConnecting(because problem: SignInProblem? = nil) {
        for account in accounts { account.cancelConnecting(because: problem) }
    }

    func cameBack() async {
        for account in accounts { await account.cameBack() }
    }

    func stop() async {
        for account in accounts { await account.service.stop() }
    }

    private func changed(_ account: TranslationAccount) {
        if account.id == chosenID, !account.isReady { isOn = false }
        guard !isOn, !chosen.isReady, let other = account.isReady ? account : ready.first else { return }
        chosenID = other.id
    }

    var translator: (any Translating)? {
        writesEnglish ? Translator(translation: self, account: chosen, service: chosen.service) : nil
    }

    fileprivate func translate(_ text: String, by account: TranslationAccount) async throws -> String {
        asked = account.id
        return try await account.translate(text)
    }
}

private struct Translator: Translating {
    let translation: Translation
    let account: TranslationAccount
    let service: any TranslationService

    func extraTime(for text: String) -> Duration { service.extraTime(for: text) }
    func prepare() async { await service.prepare() }
    func translate(_ text: String) async throws -> String { try await translation.translate(text, by: account) }
}

#if os(macOS)
extension TranslatorID {
    var usagePage: URL? {
        switch self {
        case .chatGPT: ChatGPTAddresses.usage
        case .claudeCode: ClaudeCode.usage
        case .claudeKey: TranslationAPI.claudeUsage
        case .antigravity, .gemma: nil
        case .geminiKey: TranslationAPI.geminiUsage
        }
    }

    var keysPage: URL? {
        switch self {
        case .claudeKey: TranslationAPI.claudeKeys
        case .geminiKey: TranslationAPI.geminiKeys
        default: nil
        }
    }
}

extension AppModel {
    func write(inEnglish: Bool) {
        if inEnglish, !translation.chosen.isReady {
            navigation.wantsTranslation = true
            windows.show(self, .settings)
            return
        }
        translation.isOn = inEnglish
    }

    func manageUsage(_ id: TranslatorID) {
        if let page = id.usagePage { NSWorkspace.shared.open(page) }
    }
}
#endif
