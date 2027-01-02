#if os(macOS)
import AppKit
#endif
import EhkiCore
import EhkiTranslation
import Foundation
import Observation

@MainActor
@Observable
final class TranslationAccount: Identifiable {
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
        case download(DownloadTrouble)
    }

    nonisolated let id: TranslatorID
    let way: TranslationWay
    let modelUpdate: ModelUpdate?
    let toolUpdate: ToolUpdate?
    private(set) var state = State.disconnected
    private(set) var models: [TranslationModel] = []
    private(set) var trouble: Trouble?
    private(set) var hasConnectedBefore: Bool
    private(set) var downloaded = 0.0
    var isWelcoming = false

    private(set) var isSwitchedOn: Bool { didSet { defaults.set(!isSwitchedOn, forKey: key("isOff")) } }
    var model: TranslationModel? { didSet { defaults.set(try? JSONEncoder().encode(model), forKey: key("translationModel")) } }
    private var wantedEffort: TranslationEffort? { didSet { defaults.set(wantedEffort?.rawValue, forKey: key("translationEffort")) } }

    private let defaults: UserDefaults
    private let open: @Sendable (URL) async -> Void
    private var connecting: Task<Void, Never>?
    private var stoppedBecause: SignInProblem?
    @ObservationIgnored var onChange: (TranslationAccount) -> Void = { _ in }
    @ObservationIgnored var onSignInEnd: () -> Void = {}

    init(
        _ id: TranslatorID, way: TranslationWay, updater: (any ProgramUpdating)? = nil, defaults: UserDefaults,
        open: @escaping @Sendable (URL) async -> Void
    ) {
        self.id = id
        self.way = way
        toolUpdate = updater.map { ToolUpdate(id, updater: $0, defaults: defaults) }
        modelUpdate = if case let .download(service) = way {
            ModelUpdate { await service.updatePart() } install: { try await service.update(progress: $0) }
        } else { nil }
        self.defaults = defaults
        self.open = open
        func key(_ name: String) -> String { Self.key(name, for: id) }
        isSwitchedOn = !defaults.bool(forKey: key("isOff"))
        model = defaults.data(forKey: key("translationModel")).flatMap { try? JSONDecoder().decode(TranslationModel.self, from: $0) }
        wantedEffort = defaults.string(forKey: key("translationEffort")).flatMap(TranslationEffort.init)
        hasConnectedBefore = defaults.bool(forKey: key("hasConnected"))
    }

    private static func key(_ name: String, for id: TranslatorID) -> String {
        guard id == .chatGPT else { return "\(id.rawValue).\(name)" }
        return switch name {
        case "hasConnected": "hasConnectedChatGPT"
        case "isOff": "chatGPTIsOff"
        default: name
        }
    }

    private func key(_ name: String) -> String { Self.key(name, for: id) }

    var service: any TranslationService { way.service }

    var effort: TranslationEffort? {
        get { model?.thinking(wantedEffort).effort }
        set { wantedEffort = newValue }
    }

    var isConnected: Bool { if case .connected = state { true } else { false } }
    var isReady: Bool { isConnected && isSwitchedOn }
    var mayTranslate: Bool { isSwitchedOn && (isConnected || hasConnectedBefore) }

    func start() async {
        guard hasConnectedBefore || isDownload, state == .disconnected else { return }
        await checkDownload()
        do {
            if let name = try await service.account() { state = .connected(name) }
            await modelUpdate?.check()
        } catch {
            trouble = .keychain
        }
    }

    func connect(asAnother: Bool = false) {
        switch way {
        case let .browser(service):
            let page = CallbackPage(
                title: String(localized: "Back to Ehki"), detail: String(localized: "You can close this page. Ehki shows if it is connected."),
                isRightToLeft: AppLanguage.isArabic
            )
            connect { [open] in try await service.connect(asAnother: asAnother, page: page, open: open) }
        case let .program(service): connect { try await service.connect() }
        case let .download(service):
            connect { [weak self] in
                try await service.install { part in
                    Task { @MainActor in
                        if self?.state == .connecting { self?.downloaded = part }
                    }
                }
            }
        case .key: break
        }
    }

    private func checkDownload() async {
        if case let .download(service) = way { downloaded = await service.downloadedPart() }
    }

    func connect(key: String) {
        guard case let .key(service) = way else { return }
        connect { try await service.connect(key: key) }
    }

    private func connect(_ work: @escaping @Sendable () async throws -> String) {
        guard connecting == nil, !isConnected, state != .disconnecting else { return }
        trouble = nil
        stoppedBecause = nil
        state = .connecting
        connecting = Task {
            do {
                state = .connected(try await work())
                isSwitchedOn = true
                if !hasConnectedBefore {
                    hasConnectedBefore = true
                    isWelcoming = id == .chatGPT
                    defaults.set(true, forKey: key("hasConnected"))
                }
                onChange(self)
                onSignInEnd()
                #if os(macOS)
                if isBrowserAccount { NSApp?.activate() }
                #endif
                await loadModels()
            } catch {
                state = .disconnected
                onSignInEnd()
                if let problem = error as? SignInProblem ?? stoppedBecause { trouble = .signIn(problem) }
                if isDownload {
                    await checkDownload()
                    trouble = DownloadTrouble(error).map(Trouble.download)
                }
            }
            connecting = nil
        }
    }

    func cancelConnecting(because problem: SignInProblem? = nil) {
        stoppedBecause = problem
        connecting?.cancel()
    }

    func cameBack() async {
        guard state == .connecting, case let .browser(service) = way else { return }
        await service.cameBack()
    }

    var isBrowserAccount: Bool { if case .browser = way { true } else { false } }
    var isDownload: Bool { if case .download = way { true } else { false } }
    var spaceNeeded: Int64 { if case let .download(service) = way { service.spaceNeeded } else { 0 } }
    var canBeRemoved: Bool {
        isConnected || (state == .disconnected && (isDownload ? downloaded > 0 : hasConnectedBefore && !isBrowserAccount))
    }

    func disconnect() {
        guard canBeRemoved else { return }
        let before = state
        state = .disconnecting
        trouble = nil
        onChange(self)
        Task {
            do {
                await modelUpdate?.stop()
                let isConfirmed = try await service.disconnect()
                toolUpdate?.forget()
                state = .disconnected
                models = []
                downloaded = 0
                if !isBrowserAccount {
                    hasConnectedBefore = false
                    defaults.set(false, forKey: key("hasConnected"))
                }
                if !isConfirmed { trouble = .notConfirmed }
            } catch {
                state = before
                trouble = isDownload ? .download(.notRemoved) : .keychain
            }
        }
    }

    func switchOn(_ isOn: Bool) {
        isSwitchedOn = isOn
        onChange(self)
    }

    func loadModels() async {
        guard isConnected else { return }
        do {
            _ = try await chooseFromAccount()
            if trouble == .modelsFailed { trouble = nil }
        } catch TranslationProblem.signedOut {
            if isConnected { state = .disconnected }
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

    func lookForUpdates() async {
        guard isConnected else { return }
        await modelUpdate?.check()
        await toolUpdate?.look()
    }

    func updateTool() {
        toolUpdate?.start { [weak self] in await self?.loadModels() }
    }

    #if os(macOS)
    func openClaudeApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") else { return }
        Task { [open] in await open(app) }
    }
    #endif

    func waitUntilDone() async {
        await connecting?.value
    }

    func translate(_ text: String) async throws -> String {
        try await ask { [service] in try await service.translate(text, with: $0) }
    }

    func answer(_ question: AIQuestion) async throws -> String {
        guard let service = service as? any AnsweringService else { throw TranslationProblem.failed }
        return try await ask { try await service.answer(question, with: $0) }
    }

    private func ask(_ work: @Sendable (TranslationModel) async throws -> String) async throws -> String {
        do {
            let chosen = if let model { model } else { try await chooseFromAccount() }
            return try await work(chosen.thinking(wantedEffort))
        } catch TranslationProblem.signedOut {
            if isConnected { state = .disconnected }
            throw TranslationProblem.signedOut
        }
    }
}
