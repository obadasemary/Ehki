import AppKit
import Carbon.HIToolbox
import EhkiCore
import EhkiEngines
import EhkiLibrary
import Observation
import os

@MainActor
@Observable
final class AppModel {
    enum Download: Equatable {
        case absent
        case running(Double)
        case installed
        case failed(String)
    }

    let place: Place
    let settings: AppSettings
    let words: WordStore
    let history: History
    let iCloud: ICloud?
    let microphoneCheck: MicrophoneCheck
    let navigation = Navigation()
    let windows = Windows()
    let translation: Translation
    let qwenCleo: QwenCleoEngine
    let cohere: CohereDictation
    private(set) var session: DictationSession!
    private(set) var firstRun: FirstRun!
    private(set) var meetings: Meetings!
    @ObservationIgnored private(set) var level: Float = 0
    private(set) var startedAt: Date?
    private(set) var downloads: [Listener: Download] = [:]
    private(set) var canListen = false
    private(set) var canType = false
    private(set) var isPressIgnored = false
    private(set) var isHinting = false
    private(set) var isKeyboardBlocked = false

    let updates = Updates()
    let modelUpdates: [Listener: ModelUpdate]
    private let store: ModelStore
    private let tinyASR: any SpeechEngine
    private let inserter: any Inserting
    private let keyboardIsLocked: () -> Bool
    private let longestDictation: Duration
    private let longestGoodbye = Duration.seconds(20)
    private var holdKey = HoldKey()
    private var lastKeys: SpeakingKeys?
    private(set) var keys: KeyMonitor!
    private var pill: PillController!
    private var meetingPill: MeetingPillController!
    private(set) var edgeMark: EdgeMarkController!
    private var limit: Task<Void, Never>?
    private var pendingBegin: Task<Void, Never>?
    private var hint: Task<Void, Never>?
    private let log = Logger(subsystem: "app.ehki", category: "keys")
    private static let shortcutPause = Duration.milliseconds(150)
    private var ignoredPress: (at: ContinuousClock.Instant, ending: Task<Void, Never>?)?
    private var isQuitting = false
    private var downloadTasks: [Listener: Task<Void, Never>] = [:]
    private var cleanup: (words: [Word], packs: Set<WordPack.ID>, rules: Cleanup)?

    init(
        place: Place = Place(), inserter: (any Inserting)? = nil, tinyASR: (any SpeechEngine)? = nil, longestDictation: Duration = .seconds(300),
        keyboardIsLocked: @escaping () -> Bool = { IsSecureEventInputEnabled() },
        isPressed: @escaping @Sendable (SpeakingKeys) -> Bool = KeyMonitor.isReallyPressed
    ) {
        self.inserter = inserter ?? TextInserter()
        self.longestDictation = longestDictation
        self.keyboardIsLocked = keyboardIsLocked
        self.place = place
        let support = place.folder
        settings = AppSettings(defaults: place.defaults)
        history = History(limit: settings.historyLimit, open: place.openLibrary, setAside: place.setLibraryAside)
        microphoneCheck = MicrophoneCheck(makeRecorder: place.makeMeter)
        translation = Translation(ways: place.translators, updates: place.programUpdates, defaults: place.defaults, open: place.openPage)
        words = WordStore(file: support.appending(path: "words.json"))
        iCloud = place.iCloud.map { [words, settings, history] in
            ICloud(parts: $0, folder: support.appending(path: "Sync"), words: words, settings: settings, history: history)
        }
        store = ModelStore(folder: support.appending(path: "Models"))
        self.tinyASR = tinyASR ?? TinyASREngine(models: Bundle.main.resourceURL!.appending(path: "TinyASR"))
        let package = ModelPackage.qwenCleo
        qwenCleo = QwenCleoEngine(
            executable: Bundle.main.bundleURL.appending(path: "Contents/Helpers/llama-server"),
            model: store.location(of: package.files[1], in: package),
            projector: store.location(of: package.files[0], in: package)
        )
        cohere = CohereDictation(helper: ListenerHelper(
            executable: Bundle.main.bundleURL.appending(path: "Contents/Helpers/EhkiListener"),
            voiceModel: Bundle.main.resourceURL!.appending(path: "silero-vad-v6.2-F32.gguf"),
            speechModel: store.location(of: ModelPackage.cohere.files[0], in: .cohere), idleLimit: .seconds(15 * 60)
        ))
        modelUpdates = [
            .qwenCleo: Self.update(of: .qwenCleo, in: store) { [qwenCleo] in await qwenCleo.server.modelChanged() },
            .cohere: Self.update(of: .cohere, in: store) { [cohere] in await cohere.helper.modelChanged() },
        ]
        let recorder = place.makeRecorder(
            { @MainActor [weak self] in self?.settings.microphone },
            { [weak self] level in Task { @MainActor in self?.level = level } }
        )
        session = DictationSession(
            recorder: recorder, tinyASR: self.tinyASR, large: [.qwenCleo: qwenCleo, .cohere: cohere], inserter: self.inserter
        ) { [unowned self] in
            DictationOptions(listener: listener, language: settings.language, cleanup: currentCleanup(), translator: translation.translator)
        }
        session.onWrite = { [weak self] in self?.save($0) }
        session.onPhase = { [weak self] _ in self?.phaseChanged() }
        firstRun = FirstRun(model: self)
        meetings = Meetings(model: self)
        iCloud?.share(meetings)
        windows.onShow = { [weak self] in self.map { $0.place.showTheme($0.settings.theme) } }
        windows.onClose = { [weak self] in self?.firstRun.windowClosed() }
        keys = KeyMonitor(choices: settings.speakingKeys, isPressed: isPressed) { [weak self] key, time in
            DispatchQueue.main.async { self?.receive(key, at: time) }
        }
        pill = PillController(model: self)
        meetingPill = MeetingPillController(model: self)
        edgeMark = EdgeMarkController(model: self)
        for listener in Listener.allCases { checkInstalled(listener) }
        Task { [store, modelUpdates] in
            for (listener, update) in modelUpdates {
                if let package = listener.package { await store.settle(package) }
                await update.check()
            }
        }
    }

    private static func update(of package: ModelPackage, in store: ModelStore, then finish: @escaping @Sendable () async -> Void) -> ModelUpdate {
        ModelUpdate { store.updatePart(of: package) } install: { progress in
            try await store.install(package, progress: progress)
            await finish()
        }
    }

    var listener: Listener {
        isInstalled(settings.listener) ? settings.listener : .tinyASR
    }

    func isInstalled(_ listener: Listener) -> Bool { listener == .tinyASR || downloads[listener] == .installed }

    private func checkInstalled(_ listener: Listener) {
        guard let package = listener.package else { return }
        downloads[listener] = store.isInstalled(package) ? .installed : .absent
    }

    var isKeyboardLocked: Bool { keyboardIsLocked() }

    var microphoneName: String {
        let chosen = settings.microphone.flatMap { id in place.microphones().first { $0.id == id } }
        return (chosen ?? place.defaultMicrophone())?.name ?? String(localized: "No microphone")
    }

    var isChosenMicrophoneMissing: Bool {
        settings.microphone.map { id in !place.microphones().contains { $0.id == id } } ?? false
    }

    func start() {
        followTheme()
        history.start()
        if let iCloud { Task { await iCloud.start() } }
        Task { await translation.start() }
        Task { await meetings.start() }
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startNewDay() }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.keys.checkHeldKey()
                    self?.iCloud?.lookAgain()
                }
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.iCloud?.lookAgain() }
        }
        pill.start()
        meetingPill.start()
        keepListenerLoaded()
        Task { [tinyASR] in try? await tinyASR.prepare() }
        Task {
            while !Task.isCancelled {
                checkPermissions()
                checkKeyboard()
                try? await Task.sleep(for: .seconds(canListen && canType && !session.isListening ? 2 : 1))
            }
        }
        if place.looksForUpdates { updates.start() }
        checkPermissions()
        if place.showsEdgeMark { edgeMark.start() }
        if !settings.finishedSetup || !canListen || !canType { windows.show(self, .home) }
    }

    func followTheme() {
        let theme = withObservationTracking {
            settings.theme
        } onChange: { [weak self] in
            Task { @MainActor in self?.followTheme() }
        }
        place.showTheme(theme)
    }

    func startNewDay() {
        history.apply(settings.historyLimit)
        meetings.removeOldAudio()
        iCloud?.lookAgain(evenIfJustLooked: true)
    }

    func keepHistory(_ limit: HistoryLimit) {
        settings.historyLimit = limit
        history.apply(limit)
        iCloud?.limitChanged()
    }

    func remember(_ written: String, heard: [String]) {
        words.words.remember(written, heard: heard)
    }

    func save(_ written: WrittenDictation) {
        history.add(Dictation(
            date: written.date, text: written.text, heard: written.heard, spoken: written.spoken, appName: written.appName,
            appBundleID: written.appBundleID, listener: written.listener, speakingTime: written.speakingTime,
            waitingTime: written.waitingTime, origin: iCloud?.origin(of: written.date)
        ))
    }

    func currentCleanup() -> Cleanup {
        let packs = settings.writesEnglish ? settings.packs : []
        if let cleanup, cleanup.words == words.words, cleanup.packs == packs { return cleanup.rules }
        let rules = Cleanup(words: WordList(own: words.words, builtIn: WordPack.words(in: packs)))
        cleanup = (words.words, packs, rules)
        return rules
    }

    func choose(_ listener: Listener) {
        if !isInstalled(listener) {
            navigation.wantsListeners = true
            windows.show(self, .settings)
            return
        }
        settings.listener = listener
    }

    func choose(_ choices: [SpeakingKeys]) {
        guard !choices.isEmpty else { return }
        settings.speakingKeys = choices
        keys.choose(choices)
        startOver()
    }

    func add(_ choice: SpeakingKeys) -> SpeakingKeys.Problem? {
        if let problem = choice.problem(among: settings.speakingKeys) { return problem }
        choose(settings.speakingKeys + [choice])
        return nil
    }

    func remove(_ choice: SpeakingKeys) {
        choose(settings.speakingKeys.filter { $0.id != choice.id })
    }

    func use(_ choice: SpeakingKeys, _ style: HoldKey.Style) {
        choose(settings.speakingKeys.map { $0.id == choice.id ? SpeakingKeys($0.modifiers, key: $0.key, style: style) : $0 })
    }

    private func startOver() {
        pendingBegin?.cancel()
        pendingBegin = nil
        session.finish()
        holdKey.reset()
    }

    var howToSpeak: String {
        HoldKey.Style.allCases.compactMap { style in
            let chosen = settings.speakingKeys.filter { $0.style == style }
            guard !chosen.isEmpty else { return nil }
            let keys = SpeakingKeys.title(of: chosen)
            return switch style {
            case .hold:
                String(localized: "Hold \(keys) anywhere, speak, then release. Or press it twice to speak without holding, and once to stop.")
            case .press: String(localized: "Press \(keys) anywhere, speak, then press it again.")
            case .doublePress: String(localized: "Press \(keys) twice anywhere, speak, then press it once.")
            }
        }.joined(separator: "\n")
    }

    func toggleFromMenu() {
        if session.isBusy {
            session.finish()
        } else {
            holdKey.startHandsFree()
            apply(.beginHandsFree)
        }
    }

    var lastText: String? { session.lastText ?? history.latest?.text }

    func copyLast() {
        guard let lastText else { return }
        copy(lastText)
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func askForMicrophone() {
        if place.canAskForMicrophone() {
            Task {
                await place.askForMicrophone()
                checkPermissions()
            }
        } else {
            place.openPrivacy("Privacy_Microphone")
        }
    }

    func askForAccessibility() {
        firstRun.askForAccessibility()
    }

    func install(_ listener: Listener) {
        guard let package = listener.package, downloadTasks[listener] == nil else { return }
        downloads[listener] = .running(0)
        downloadTasks[listener] = Task {
            do {
                try await store.install(package) { [weak self] progress in
                    Task { @MainActor in
                        if case .running = self?.downloads[listener] { self?.downloads[listener] = .running(progress) }
                    }
                }
                downloads[listener] = .installed
                settings.listener = listener
            } catch is CancellationError {
                downloads[listener] = .absent
            } catch let error as URLError where error.code == .cancelled {
                downloads[listener] = .absent
            } catch ModelStoreError.notEnoughSpace {
                let size = listener.spaceNeeded
                downloads[listener] = .failed(String(localized: "Not enough free space. \(listener.name) needs about \(size) GB."))
            } catch ModelStoreError.badChecksum {
                downloads[listener] = .failed(String(localized: "The downloaded file was damaged and was removed. Try again."))
            } catch {
                downloads[listener] = .failed(String(localized: "The download stopped. Try again and it continues from where it was."))
            }
            downloadTasks[listener] = nil
        }
    }

    func pauseDownload(of listener: Listener) {
        downloadTasks[listener]?.cancel()
    }

    func remove(_ listener: Listener) {
        guard let package = listener.package else { return }
        if settings.listener == listener { settings.listener = .tinyASR }
        Task {
            await modelUpdates[listener]?.stop()
            switch listener {
            case .tinyASR: break
            case .qwenCleo: await qwenCleo.server.stop()
            case .cohere: await cohere.helper.stop()
            }
            try? await store.remove(package)
            checkInstalled(listener)
        }
    }

    func checkPermissions() {
        let canListen = place.canListen()
        let canType = place.canType()
        if self.canListen != canListen { self.canListen = canListen }
        if self.canType != canType { self.canType = canType }
        guard !isQuitting else { return }
        if place.listensToKeys {
            if canType, !keys.isRunning {
                keys.restart()
            } else if !canType {
                keys.stop()
            }
        }
        firstRun.check(areKeysRunning: place.areKeysRunning?() ?? (!place.listensToKeys || keys.isRunning))
    }

    func receive(_ key: KeyMonitor.Key, at time: TimeInterval) {
        switch key {
        case let .holdDown(keys):
            if keys.id != lastKeys?.id { holdKey.forgetTap() }
            lastKeys = keys
            holdKey.style = keys.style
            apply(holdKey.handle(.down, at: time))
        case .holdUp:
            endIgnoredPress()
            apply(holdKey.handle(.up, at: time))
        case .other:
            apply(holdKey.handle(.otherKey, at: time))
        case .click:
            apply(holdKey.handle(.click, at: time))
        case .escape:
            if session.isBusy { cancel() }
        }
    }

    private func phaseChanged() {
        meetings.dictationChanged(session.isListening)
        keys.takesEscape = session.isBusy
        firstRun.hear(session.phase, inBox: inserter.lastPlace.appBundleID == Bundle.main.bundleIdentifier)
        guard !session.isListening else { return }
        limit?.cancel()
        if holdKey.isActive, pendingBegin == nil { holdKey.reset() }
    }

    func checkKeyboard() {
        let isBlocked = keyboardIsLocked()
        if isKeyboardBlocked != isBlocked { isKeyboardBlocked = isBlocked }
        if isBlocked { keys.checkHeldKey() }
    }

    private func ignorePress() {
        ignoredPress?.ending?.cancel()
        ignoredPress = (.now, nil)
        isPressIgnored = true
    }

    private func endIgnoredPress() {
        guard let press = ignoredPress, press.ending == nil else { return }
        ignoredPress?.ending = Task { [weak self] in
            try? await Task.sleep(until: press.at + .seconds(1.5))
            guard !Task.isCancelled else { return }
            self?.isPressIgnored = false
            self?.ignoredPress = nil
        }
    }

    var wantsQwenCleoLoaded: Bool { settings.keepsQwenCleoLoaded && listener == .qwenCleo }
    var wantsCohereLoaded: Bool { settings.keepsCohereLoaded && listener == .cohere }

    private func keepListenerLoaded() {
        withObservationTracking {
            _ = (wantsQwenCleoLoaded, wantsCohereLoaded)
        } onChange: { [weak self] in
            Task { @MainActor in self?.keepListenerLoaded() }
        }
        Task {
            await qwenCleo.server.keepLoaded(wantsQwenCleoLoaded)
            await cohere.helper.keepLoaded(wantsCohereLoaded)
            if wantsQwenCleoLoaded { try? await qwenCleo.prepare() }
            if wantsCohereLoaded { try? await cohere.prepare() }
        }
    }

    var isInUse: Bool { session.isBusy || meetings.isRecording }

    func finishBeforeQuitting() async {
        isQuitting = true
        keys.stop()
        session.finish()
        session.finishWithoutTranslating()
        translation.cancelConnecting()
        let deadline = ContinuousClock.now + longestGoodbye
        while session.isBusy, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        session.cancel()
        await inserter.waitUntilDone()
        await history.waitUntilDone()
        await iCloud?.finish()
        await meetings.finishBeforeQuitting()
        await qwenCleo.server.stop()
        await cohere.helper.stop()
        await translation.stop()
    }

    func cancel() {
        session.cancel(offeringUndo: true)
    }

    private func apply(_ action: HoldKey.Action?) {
        if let action { log.notice("key action=\(String(describing: action), privacy: .public)") }
        if action != nil { stopHinting() }
        switch action {
        case .begin:
            guard lastKeys?.waitsForMore(among: settings.speakingKeys) == true else { return begin() }
            pendingBegin = Task { [weak self] in
                try? await Task.sleep(for: Self.shortcutPause)
                guard !Task.isCancelled else { return }
                self?.beginPending()
            }
        case .beginHandsFree:
            begin()
            session.lock()
        case .lock:
            beginPending()
            session.lock()
        case .finish:
            beginPending()
            session.finish()
        case .cancel, .tap:
            pendingBegin?.cancel()
            pendingBegin = nil
            session.cancel()
            if action == .tap { showHint() }
        case nil: break
        }
    }

    private func beginPending() {
        guard let pendingBegin else { return }
        pendingBegin.cancel()
        self.pendingBegin = nil
        begin()
    }

    private func showHint() {
        hint = Task { [weak self] in
            try? await Task.sleep(for: .seconds(HoldKey.doubleTapGap + 0.05))
            guard !Task.isCancelled, let self, !session.isBusy else { return }
            session.dismiss()
            isHinting = true
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            isHinting = false
        }
    }

    private func stopHinting() {
        hint?.cancel()
        if isHinting { isHinting = false }
    }

    private func begin() {
        guard canListen, !isQuitting else {
            holdKey.reset()
            if !isQuitting { windows.show(self, .home) }
            return
        }
        guard session.begin() else {
            holdKey.reset()
            ignorePress()
            return
        }
        level = 0
        startedAt = .now
        checkKeyboard()
        limit?.cancel()
        limit = Task { [weak self, longestDictation] in
            try? await Task.sleep(for: longestDictation)
            guard !Task.isCancelled else { return }
            self?.session.finish()
        }
    }
}
