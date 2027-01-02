import AVFAudio
import CryptoKit
import EhkiCore
import EhkiEngines
import EhkiKeyboard
import EhkiLibrary
import EhkiSync
import EhkiTranscriber
import EhkiTranslation
import Foundation
import Metal
import Observation
import UIKit

struct PhonePlace {
    var folder = URL.applicationSupportDirectory.appending(path: "Ehki", directoryHint: .isDirectory)
    var defaults = UserDefaults.standard
    var shared = SharedFolder.ofThisGroup()
    var outboxKey = OutboxKey.load
    var openLibrary: @Sendable () throws -> any DictationLibrary = {
        try EncryptedLibrary(folder: EncryptedLibrary.standardFolder, key: LibraryKey.load())
    }
    var setLibraryAside: @Sendable () throws -> Void = { _ = try EncryptedLibrary.setAside() }
    var iCloud = ICloudParts.ofThisApp()
    var makeRecorder: () -> any PhoneRecording = { PhoneRecorder() }
    var makeStore: (URL) -> ModelStore = { ModelStore(folder: $0) }
    var canRunCohere: @MainActor () -> Bool = { PhonePlace.isLikeTheTestedTablet }
    var chatGPT = ChatGPTAddresses.real
    var signInSecret: any SecretStore = KeychainSecret()
    var canListen: () -> Bool? = {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: true
        case .denied: false
        default: nil
        }
    }
    var hasKeyboard: () -> Bool = {
        let keyboards = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        return keyboards.contains { $0.hasPrefix("\(Bundle.main.bundleIdentifier ?? "").Keyboard") }
    }
}

extension PhonePlace {
    @MainActor private static var isLikeTheTestedTablet: Bool {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        #if targetEnvironment(simulator)
        return isPad
        #else
        let hasTestedGraphics = MTLCreateSystemDefaultDevice()?.supportsFamily(.apple9) == true
        return CohereSupport.canRun(isPad: isPad, hasTestedGraphics: hasTestedGraphics, memory: ProcessInfo.processInfo.physicalMemory)
        #endif
    }
}

@MainActor
private final class KeptHere: Inserting {
    let lastPlace = TypingPlace()
    func rememberTarget() {}
    func insert(_: String) async -> InsertionResult { .inserted }
}

@MainActor
@Observable
final class AppModel {
    let settings: AppSettings
    let words: WordStore
    let history: History
    let navigation = Navigation()
    let translation: Translation
    private(set) var iCloud: ICloud?
    private(set) var firstRun: FirstRun!
    @ObservationIgnored private(set) var session: DictationSession!
    @ObservationIgnored let recorder: any PhoneRecording
    let cohereDownload: ModelDownload?
    @ObservationIgnored let cohere: CohereInApp?
    private(set) var leftWhileWriting = false
    private(set) var canListen: Bool?
    private(set) var hasKeyboard = false
    private(set) var keyboardWorks = false
    private(set) var copied: String?
    @ObservationIgnored private let place: PhonePlace
    @ObservationIgnored private var cleanup: (words: [Word], packs: Set<WordPack.ID>, rules: Cleanup)?
    @ObservationIgnored private var forgettingCopy: Task<Void, Never>?
    @ObservationIgnored private var limit: Task<Void, Never>?
    @ObservationIgnored private var outbox: Outbox { Outbox(place.shared, key: place.outboxKey()) }
    @ObservationIgnored private var isTaking = false
    private static let longest = Duration.seconds(600)

    init(place: PhonePlace = PhonePlace()) {
        self.place = place
        settings = AppSettings(defaults: place.defaults)
        words = WordStore(file: place.folder.appending(path: "words.json"))
        history = History(limit: settings.historyLimit, open: place.openLibrary, setAside: place.setLibraryAside)
        recorder = place.makeRecorder()
        if place.canRunCohere() {
            let store = place.makeStore(place.folder.appending(path: "Models", directoryHint: .isDirectory))
            SpeechModel.silence()
            let cohere = CohereInApp(file: store.location(of: ModelPackage.cohere.files[0], in: .cohere)) {
                SpeechModel(path: $0.path, on: .graphicsOnly)
            }
            self.cohere = cohere
            cohereDownload = ModelDownload(.cohere, in: store) { await cohere.release() }
        } else {
            cohere = nil
            cohereDownload = nil
        }
        translation = Translation.onThisPhone(place)
        iCloud = place.iCloud.map { ICloud(parts: $0, folder: place.folder, words: words, settings: settings, history: history) }
        firstRun = FirstRun(model: self)
        session = DictationSession(
            recorder: recorder, tinyASR: TinyASREngine(models: Self.models), large: cohere.map { [.cohere: $0] } ?? [:], inserter: KeptHere(),
            patience: .seconds(15)
        ) { [unowned self] in
            DictationOptions(listener: listener, language: settings.language, cleanup: currentCleanup(), translator: translation.translator)
        }
        session.onWrite = { [weak self] in self?.save($0) }
        session.onPhase = { [weak self] in self?.phaseChanged($0) }
        cohereDownload?.onRunning = { UIApplication.shared.isIdleTimerDisabled = $0 }
        cohereDownload?.onInstall = { [weak self] in
            guard let self else { return }
            settings.listener = .cohere
            Task { [cohere] in try? await cohere?.prepare() }
        }
        AppLanguage.use(settings.interfaceLanguage)
        check()
    }

    var listener: Listener { settings.listener == .cohere && cohereDownload?.isInstalled == true ? .cohere : .tinyASR }

    func removeCohere() {
        settings.listener = .tinyASR
        cohereDownload?.remove()
    }

    private static var models: URL {
        Bundle.main.builtInPlugInsURL?.appending(path: "EhkiKeyboard.appex/TinyASR") ?? Bundle.main.bundleURL
    }

    func start() {
        history.start()
        shareWithKeyboard()
        Task { await iCloud?.start() }
        Task { await translation.startOnThisPhone(place) }
    }

    func check() {
        canListen = place.canListen()
        hasKeyboard = place.hasKeyboard()
        keyboardWorks = place.shared.keyboardOpened != nil
    }

    func becameActive() {
        cohere?.comeToFront()
        cohereDownload?.cameBack()
        check()
        takeFromKeyboard()
        iCloud?.lookAgain()
        Task { await translation.cameBack() }
    }

    func wentAway() {
        if session.isListening { session.finish() }
        if session.phase == .working { leftWhileWriting = true }
        cohere?.leaveFront()
        cohereDownload?.wentAway()
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        id = app.beginBackgroundTask { MainActor.assumeIsolated { app.endBackgroundTask(id) } }
        Task {
            await cohere?.release()
            await session.waitUntilDone()
            await history.waitUntilDone()
            await iCloud?.waitUntilDone()
            await translation.waitUntilSignedIn()
            app.endBackgroundTask(id)
        }
    }

    func memoryIsShort() {
        Task { await cohere?.releaseWhenUnused() }
    }

    func willExit() { cohere?.releaseBeforeExit() }

    func lookInICloud() async {
        iCloud?.lookAgain(evenIfJustLooked: true)
        await iCloud?.waitUntilDone()
        await history.waitUntilDone()
    }

    private func shareWithKeyboard() {
        let copy = withObservationTracking {
            settings.copyForKeyboard(words: words.words)
        } onChange: { [weak self] in
            Task { @MainActor in self?.shareWithKeyboard() }
        }
        place.shared.write(copy)
    }

    func takeFromKeyboard() {
        guard !isTaking else { return }
        isTaking = true
        Task {
            defer { isTaking = false }
            await outbox.handOver(keepsHistory: history.limit != .off) { [history] in
                let saved = try? await history.inLibrary { try await $0.dictations(matching: "", before: nil, limit: .max) }
                return Set((saved ?? []).map(\.id))
            } add: { [weak self] said in
                guard let self else { return }
                history.add(Dictation(
                    id: said.id, date: said.date, text: said.text, heard: said.heard, appName: nil, appBundleID: nil, listener: said.listener,
                    speakingTime: said.speakingTime, waitingTime: said.waitingTime, origin: iCloud?.origin(of: said.date)
                ))
            } areSaved: { [history] in
                await history.waitUntilDone()
                return history.problem == nil && history.unsavedCount == 0
            }
        }
    }

    func speak() {
        if session.isListening { return session.finish() }
        guard canListen != false else { return openSettings() }
        guard canListen == true else {
            Task {
                await askForMicrophone()
                if canListen == true { session.begin() }
            }
            return
        }
        session.begin()
    }

    private func phaseChanged(_ phase: DictationSession.Phase) {
        limit?.cancel()
        if phase == .starting { leftWhileWriting = false }
        guard phase == .listening else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        limit = Task { [weak self] in
            try? await Task.sleep(for: Self.longest)
            if !Task.isCancelled { self?.session.finish() }
        }
    }

    func askForMicrophone() async {
        guard canListen != false else { return openSettings() }
        _ = await AVAudioApplication.requestRecordPermission()
        check()
    }

    func openSettings() {
        URL(string: UIApplication.openSettingsURLString).map { UIApplication.shared.open($0) }
    }

    func copy(_ text: String) {
        UIPasteboard.general.string = text
        copied = text
        forgettingCopy?.cancel()
        forgettingCopy = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = nil }
        }
    }

    func keepHistory(_ limit: HistoryLimit) {
        settings.historyLimit = limit
        history.apply(limit)
        iCloud?.limitChanged()
    }

    func remember(_ written: String, heard: [String]) {
        words.words.remember(written, heard: heard)
    }

    var howToSpeak: String { String(localized: "Tap the button and speak, or speak from the Ehki keyboard in any app.", bundle: AppLanguage.bundle) }

    private func save(_ written: WrittenDictation) {
        history.add(Dictation(
            date: written.date, text: written.text, heard: written.heard, spoken: written.spoken, appName: nil, appBundleID: nil, listener: written.listener,
            speakingTime: written.speakingTime, waitingTime: written.waitingTime, origin: iCloud?.origin(of: written.date)
        ))
    }

    private func currentCleanup() -> Cleanup {
        let packs = settings.writesEnglish ? settings.packs : []
        if let cleanup, cleanup.words == words.words, cleanup.packs == packs { return cleanup.rules }
        let rules = Cleanup(words: WordList(own: words.words, builtIn: WordPack.words(in: packs)))
        cleanup = (words.words, packs, rules)
        return rules
    }
}

extension ICloudParts {
    static func ofThisApp() -> ICloudParts? {
        func value(_ key: String) -> String? {
            (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        guard let container = value("EhkiCloudContainer"), let group = value("EhkiKeychainGroup") else { return nil }
        return ICloudParts(cloud: CloudKitCloud(container: container), keys: KeychainSharedKeys(group: group), sharesKeychain: { nil })
    }
}
