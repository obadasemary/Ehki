import AppKit
import AVFoundation
import Carbon.HIToolbox
import EhkiCore
import EhkiEngines
import EhkiLibrary
import Observation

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
    let microphoneCheck: MicrophoneCheck
    let navigation = Navigation()
    let windows = Windows()
    let qwenCleo: QwenCleoEngine
    private(set) var session: DictationSession!
    private(set) var level: Float = 0
    private(set) var startedAt: Date?
    private(set) var download = Download.absent
    private(set) var canListen = false
    private(set) var canType = false

    private let store: ModelStore
    private let tinyASR: TinyASREngine
    private var holdKey = HoldKey()
    private var keys: KeyMonitor!
    private var pill: PillController!
    private var limit: Task<Void, Never>?
    private var downloadTask: Task<Void, Never>?
    private var cleanup: (words: [Word], packs: Set<WordPack.ID>, rules: Cleanup)?
    static let longestDictation = Duration.seconds(300)

    init(place: Place = Place()) {
        self.place = place
        let support = place.folder
        settings = AppSettings(defaults: place.defaults)
        history = History(limit: settings.historyLimit, open: place.openLibrary, setAside: place.setLibraryAside)
        microphoneCheck = MicrophoneCheck(makeRecorder: place.makeMeter)
        words = WordStore(file: support.appending(path: "words.json"))
        store = ModelStore(folder: support.appending(path: "Models"))
        tinyASR = TinyASREngine(models: Bundle.main.resourceURL!.appending(path: "TinyASR"))
        let package = ModelPackage.qwenCleo
        qwenCleo = QwenCleoEngine(
            executable: Bundle.main.bundleURL.appending(path: "Contents/Helpers/llama-server"),
            model: store.location(of: package.files[1], in: package),
            projector: store.location(of: package.files[0], in: package)
        )
        let recorder = place.makeRecorder(
            { @MainActor [weak self] in self?.settings.microphone },
            { [weak self] level in Task { @MainActor in self?.level = level } }
        )
        session = DictationSession(
            recorder: recorder, tinyASR: tinyASR, qwenCleo: qwenCleo, inserter: TextInserter(), place: FocusedField.place
        ) { [unowned self] in
            DictationOptions(listener: listener, language: settings.language, cleanup: currentCleanup())
        }
        session.onWrite = { [weak self] in self?.save($0) }
        keys = KeyMonitor(choice: settings.holdKey) { [unowned self] in receive($0) }
        pill = PillController(model: self)
        download = store.isInstalled(package) ? .installed : .absent
    }

    var listener: Listener {
        settings.listener == .qwenCleo && download == .installed ? .qwenCleo : .tinyASR
    }

    var isKeyboardLocked: Bool { IsSecureEventInputEnabled() }

    var microphoneName: String {
        let chosen = settings.microphone.flatMap { id in place.microphones().first { $0.id == id } }
        return (chosen ?? place.defaultMicrophone())?.name ?? String(localized: "No microphone")
    }

    var isChosenMicrophoneMissing: Bool {
        settings.microphone.map { id in !place.microphones().contains { $0.id == id } } ?? false
    }

    func start() {
        history.start()
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startNewDay() }
        }
        pill.start()
        Task { [tinyASR] in try? await tinyASR.prepare() }
        Task {
            while !Task.isCancelled {
                checkPermissions()
                try? await Task.sleep(for: .seconds(canListen && canType ? 2 : 1))
            }
        }
        checkPermissions()
        if !settings.finishedSetup || !canListen || !canType { windows.show(self, .home) }
    }

    func startNewDay() {
        history.apply(settings.historyLimit)
    }

    func keepHistory(_ limit: HistoryLimit) {
        settings.historyLimit = limit
        history.apply(limit)
    }

    func remember(_ written: String, heard: [String]) {
        words.words.remember(written, heard: heard)
    }

    func save(_ written: WrittenDictation) {
        history.add(Dictation(
            date: written.date, text: written.text, heard: written.heard, appName: written.appName, appBundleID: written.appBundleID,
            listener: written.listener
        ))
    }

    func currentCleanup() -> Cleanup {
        if let cleanup, cleanup.words == words.words, cleanup.packs == settings.packs { return cleanup.rules }
        let rules = Cleanup(words: WordList(own: words.words, builtIn: WordPack.words(in: settings.packs)))
        cleanup = (words.words, settings.packs, rules)
        return rules
    }

    func choose(_ listener: Listener) {
        if listener == .qwenCleo, download != .installed {
            navigation.wantsListeners = true
            windows.show(self, .settings)
            return
        }
        settings.listener = listener
    }

    func choose(_ key: HoldKeyChoice) {
        settings.holdKey = key
        keys.choice = key
        holdKey.reset()
    }

    func toggleFromMenu() {
        if session.isBusy {
            holdKey.reset()
            apply(.finish)
        } else {
            holdKey.startHandsFree()
            apply(.begin)
            session.lock()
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
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                checkPermissions()
            }
        } else {
            openPrivacy("Privacy_Microphone")
        }
    }

    func askForAccessibility() {
        let asked = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if !asked { openPrivacy("Privacy_Accessibility") }
    }

    func installQwenCleo() {
        guard downloadTask == nil else { return }
        download = .running(0)
        downloadTask = Task {
            do {
                try await store.install(.qwenCleo) { [weak self] progress in
                    Task { @MainActor in
                        if case .running = self?.download { self?.download = .running(progress) }
                    }
                }
                download = .installed
                settings.listener = .qwenCleo
            } catch is CancellationError {
                download = .absent
            } catch let error as URLError where error.code == .cancelled {
                download = .absent
            } catch ModelStoreError.notEnoughSpace {
                download = .failed(String(localized: "Not enough free space. QwenCleo needs about 3.5 GB."))
            } catch ModelStoreError.badChecksum {
                download = .failed(String(localized: "The downloaded file was damaged and was removed. Try again."))
            } catch {
                download = .failed(String(localized: "The download stopped. Try again and it continues from where it was."))
            }
            downloadTask = nil
        }
    }

    func pauseDownload() {
        downloadTask?.cancel()
    }

    func removeQwenCleo() {
        settings.listener = .tinyASR
        Task {
            await qwenCleo.server.stop()
            try? await store.remove(.qwenCleo)
            download = store.isInstalled(.qwenCleo) ? .installed : .absent
        }
    }

    private func checkPermissions() {
        let canListen = place.canListen()
        let canType = place.canType()
        if self.canListen != canListen { self.canListen = canListen }
        if self.canType != canType { self.canType = canType }
        guard place.listensToKeys else { return }
        if canType, !keys.isRunning {
            keys.stop()
            keys.start()
        } else if !canType {
            keys.stop()
        }
    }

    private func openPrivacy(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    private func receive(_ key: KeyMonitor.Key) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        switch key {
        case .holdDown: applySoon(holdKey.handle(.down, at: now))
        case .holdUp: applySoon(holdKey.handle(.up, at: now))
        case .other: applySoon(holdKey.handle(.otherKey, at: now))
        case .escape:
            guard session.isBusy else { return false }
            holdKey.reset()
            DispatchQueue.main.async { [weak self] in self?.cancel() }
            return true
        }
        return false
    }

    func cancel() {
        holdKey.reset()
        limit?.cancel()
        session.cancel(offeringUndo: true)
    }

    private func applySoon(_ action: HoldKey.Action?) {
        guard let action else { return }
        DispatchQueue.main.async { [weak self] in self?.apply(action) }
    }

    private func apply(_ action: HoldKey.Action?) {
        switch action {
        case .begin:
            guard canListen else {
                holdKey.reset()
                windows.show(self, .home)
                return
            }
            guard session.begin() else {
                holdKey.reset()
                return
            }
            level = 0
            startedAt = .now
            limit?.cancel()
            limit = Task { [weak self] in
                try? await Task.sleep(for: Self.longestDictation)
                guard !Task.isCancelled, let self else { return }
                apply(holdKey.handle(.limitReached, at: 0))
            }
        case .lock: session.lock()
        case .finish:
            limit?.cancel()
            session.finish()
        case .cancel:
            limit?.cancel()
            session.cancel()
        case nil: break
        }
    }
}
