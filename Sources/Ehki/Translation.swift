import AppKit
import EhkiCore
import EhkiTranslation
import Observation

@MainActor
@Observable
final class Translation {
    enum State: Equatable {
        case disconnected
        case connecting
        case connected(String)
        case disconnecting
    }

    enum Trouble: Equatable {
        case signIn(SignInProblem)
        case modelsFailed
        case notConfirmed
        case keychain
    }

    private(set) var state = State.disconnected
    private(set) var models: [TranslationModel] = []
    private(set) var trouble: Trouble?
    private(set) var hasConnectedBefore = false
    var isWelcoming = false

    var isOn: Bool { didSet { defaults.set(isOn, forKey: "translatesToEnglish") } }
    var model: TranslationModel? { didSet { defaults.set(try? JSONEncoder().encode(model), forKey: "translationModel") } }

    private var wantedEffort: TranslationEffort? { didSet { defaults.set(wantedEffort?.rawValue, forKey: "translationEffort") } }

    private let service: any TranslationService
    private let defaults: UserDefaults
    private let open: @Sendable (URL) async -> Void
    private var connecting: Task<Void, Never>?

    init(service: any TranslationService, defaults: UserDefaults, open: @escaping @Sendable (URL) async -> Void) {
        self.service = service
        self.defaults = defaults
        self.open = open
        isOn = defaults.bool(forKey: "translatesToEnglish")
        model = defaults.data(forKey: "translationModel").flatMap { try? JSONDecoder().decode(TranslationModel.self, from: $0) }
        wantedEffort = defaults.string(forKey: "translationEffort").flatMap(TranslationEffort.init)
        hasConnectedBefore = defaults.bool(forKey: "hasConnectedChatGPT")
    }

    var effort: TranslationEffort? {
        get { model?.thinking(wantedEffort).effort }
        set { wantedEffort = newValue }
    }

    var isConnected: Bool { if case .connected = state { true } else { false } }

    var writesEnglish: Bool { isOn && (isConnected || hasConnectedBefore) }

    func start() async {
        guard hasConnectedBefore, state == .disconnected else { return }
        do {
            if let name = try await service.account() { state = .connected(name) }
        } catch {
            trouble = .keychain
        }
    }

    func connect(asAnother: Bool = false) {
        guard connecting == nil, !isConnected, state != .disconnecting else { return }
        trouble = nil
        state = .connecting
        let page = CallbackPage(
            title: String(localized: "Back to Ehki"), detail: String(localized: "You can close this page. Ehki shows if it is connected."),
            isRightToLeft: AppLanguage.isArabic
        )
        connecting = Task {
            do {
                state = .connected(try await service.connect(asAnother: asAnother, page: page, open: open))
                if !hasConnectedBefore {
                    hasConnectedBefore = true
                    isWelcoming = true
                    defaults.set(true, forKey: "hasConnectedChatGPT")
                }
                NSApp?.activate()
                await loadModels()
            } catch {
                state = .disconnected
                if let problem = error as? SignInProblem { trouble = .signIn(problem) }
            }
            connecting = nil
        }
    }

    func cancelConnecting() {
        connecting?.cancel()
    }

    func disconnect() {
        guard isConnected else { return }
        let before = state
        state = .disconnecting
        trouble = nil
        isOn = false
        Task {
            do {
                let isConfirmed = try await service.disconnect()
                state = .disconnected
                models = []
                if !isConfirmed { trouble = .notConfirmed }
            } catch {
                state = before
                trouble = .keychain
            }
        }
    }

    func loadModels() async {
        guard isConnected else { return }
        do {
            _ = try await chooseFromAccount()
            if trouble == .modelsFailed { trouble = nil }
        } catch TranslationProblem.signedOut {
            state = .disconnected
        } catch is CancellationError {
        } catch {
            if models.isEmpty { trouble = .modelsFailed }
        }
    }

    private func chooseFromAccount() async throws -> TranslationModel {
        let found = try await service.models()
        guard let first = found.first else { throw TranslationProblem.failed }
        models = found
        let chosen = found.first { $0.id == model?.id } ?? first
        if model != chosen { model = chosen }
        return chosen
    }

    func waitUntilDone() async {
        await connecting?.value
    }

    var translator: (any Translating)? { writesEnglish ? Translator(translation: self, service: service) : nil }

    fileprivate func translate(_ text: String) async throws -> String {
        do {
            let chosen = if let model { model } else { try await chooseFromAccount() }
            return try await service.translate(text, with: chosen.thinking(wantedEffort))
        } catch TranslationProblem.signedOut {
            if isConnected { state = .disconnected }
            throw TranslationProblem.signedOut
        }
    }
}

private struct Translator: Translating {
    let translation: Translation
    let service: any TranslationService

    func prepare() async { await service.prepare() }
    func translate(_ text: String) async throws -> String { try await translation.translate(text) }
}

extension AppModel {
    func write(inEnglish: Bool) {
        if inEnglish, !translation.isConnected {
            navigation.wantsTranslation = true
            windows.show(self, .settings)
            return
        }
        translation.isOn = inEnglish
    }

    func manageUsage() {
        NSWorkspace.shared.open(ChatGPTAddresses.usage)
    }
}
