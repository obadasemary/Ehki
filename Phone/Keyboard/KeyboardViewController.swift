import AVFAudio
import EhkiCore
import EhkiEngines
import EhkiKeyboard
import UIKit

private final class Board: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
    private static let listener = TinyASRStream(models: Bundle.main.bundleURL.appending(path: "TinyASR"))
    private static let offerLives = 3_600.0
    private let capture = WebCapture()
    private lazy var flow = SpeakFlow(capture: capture, listener: Self.listener)
    private var shared = SharedFolder(nil)
    private var outbox = Outbox(SharedFolder(nil), key: nil)
    private var copy = KeyboardCopy()
    private var typing = Typing(alphabet: .arabic)
    private var spoken = SpokenLanguage.arabic
    private var changes = 0
    private var wasHidden = false
    private var showsGlobe: Bool?
    private var bar: TopBar!
    private var keys: KeysView!
    private var height: NSLayoutConstraint!
    private var barHeight: NSLayoutConstraint!

    override func loadView() {
        let board = Board(frame: .zero, inputViewStyle: .keyboard)
        board.allowsSelfSizing = true
        view = board
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        readCopy()
        let look = Look(copy)
        bar = TopBar(look: look)
        keys = KeysView(look: look)
        view.clipsToBounds = false
        for part in [bar, keys] as [UIView] {
            part.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(part)
        }
        height = view.heightAnchor.constraint(equalToConstant: 270)
        height.priority = .init(999)
        barHeight = bar.heightAnchor.constraint(equalToConstant: 50)
        NSLayoutConstraint.activate([
            height, barHeight,
            bar.topAnchor.constraint(equalTo: view.topAnchor), bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keys.topAnchor.constraint(equalTo: bar.bottomAnchor), keys.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -2),
            keys.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 2), keys.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -2),
        ])
        keys.globe.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        keys.onPress = { [weak self] key, other in self?.press(key, other) }
        bar.onTap = { [weak self] in self?.tap($0) }
        joinFlow()
        if hasFullAccess { capture.attach(to: view) }
        dress()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        readCopy()
        dress()
        if wasHidden, hasFullAccess { capture.attach(to: view) }
        wasHidden = false
        flow.appear(with: keptOffer())
        if hasFullAccess { shared.noteKeyboardOpened() }
        render()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        keys.letGo()
        flow.hide()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        wasHidden = true
        capture.tearDown()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let isPad = traitCollection.userInterfaceIdiom == .pad && traitCollection.horizontalSizeClass == .regular
        let isShort = traitCollection.verticalSizeClass == .compact
        let top: CGFloat = isPad ? 60 : isShort ? 42 : 52
        let whole = top + (isPad ? 64 : isShort ? 38 : 54) * 4 + 2
        if barHeight.constant != top { barHeight.constant = top }
        if height.constant != whole { height.constant = whole }
        if showsGlobe != needsInputModeSwitchKey { render() }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        flow.memoryIsLow()
    }

    override func textDidChange(_ textInput: (any UITextInput)?) {
        super.textDidChange(textInput)
        changes += 1
        lookAtText()
        render()
    }

    private func joinFlow() {
        flow.insert = { [weak self] text in
            guard let proxy = self?.textDocumentProxy else { return }
            proxy.insertText(Joining.text(text, after: proxy.documentContextBeforeInput))
        }
        flow.field = { [weak self] in Field(document: self?.document, changes: self?.changes ?? 0) }
        flow.onHeardFirst = { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        flow.onSaid = { [weak self] said in
            guard let self, copy.keepsHistory else { return }
            outbox.put(said)
        }
        flow.onOffer = { [weak self] in _ = self?.outbox.setOffer($0) }
        flow.onChange = { [weak self] in self?.render() }
        flow.freeMemory = {
            let bytes = os_proc_available_memory()
            return bytes > 0 ? Double(bytes) / 1_048_576 : nil
        }
    }

    private var document: UUID? {
        let name = NSSelectorFromString("documentIdentifier")
        let proxy = textDocumentProxy as AnyObject
        guard proxy.responds(to: name) else { return nil }
        return proxy.perform(name)?.takeUnretainedValue() as? UUID
    }

    private func readCopy() {
        if hasFullAccess {
            shared = .ofThisGroup()
            outbox = Outbox(shared, key: OutboxKey.load())
        } else {
            shared = SharedFolder(nil)
            outbox = Outbox(shared, key: nil)
        }
        let new = shared.read()
        if new.language != copy.language || changes == 0 { spoken = new.language == .english ? .english : .arabic }
        copy = new
        AppLanguage.use(copy.interfaceLanguage.flatMap(InterfaceLanguage.init) ?? .system)
    }

    private func keptOffer() -> SaidInKeyboard? {
        guard let offer = outbox.offer else { return nil }
        if Date.now.timeIntervalSince(offer.date) < Self.offerLives { return offer }
        outbox.setOffer(nil)
        return nil
    }

    private func dress() {
        let look = Look(copy)
        view.backgroundColor = .clear
        bar.semanticContentAttribute = AppLanguage.isArabic ? .forceRightToLeft : .forceLeftToRight
        bar.traitOverrides.layoutDirection = AppLanguage.isArabic ? .rightToLeft : .leftToRight
        bar.look = look
        keys.look = look
        lookAtText()
    }

    private func lookAtText() {
        typing.look(at: textDocumentProxy.documentContextBeforeInput, capitalizes: capitalizes)
    }

    private var capitalizes: Bool {
        let proxy = textDocumentProxy
        return (proxy.autocapitalizationType ?? .sentences) != .none && ![.URL, .emailAddress].contains(proxy.keyboardType ?? .default)
    }

    private func render() {
        guard isViewLoaded, bar != nil else { return }
        let showsGlobe = needsInputModeSwitchKey
        self.showsGlobe = showsGlobe
        keys.show(typing, showsGlobe: showsGlobe)
        keys.alpha = flow.isBusy ? 0.35 : 1
        keys.isUserInteractionEnabled = !flow.isBusy
        bar.show(flow, language: spoken)
    }

    private func press(_ key: Key, _ other: String?) {
        let proxy = textDocumentProxy
        for action in typing.press(other.map(Key.letter) ?? key, before: proxy.documentContextBeforeInput, at: ProcessInfo.processInfo.systemUptime) {
            switch action {
            case let .insert(text): proxy.insertText(text)
            case .delete: proxy.deleteBackward()
            case .nextKeyboard: advanceToNextInputMode()
            case .none: break
            }
        }
        lookAtText()
        render()
    }

    private func tap(_ tap: TopBar.Tap) {
        switch tap {
        case .speak:
            flow.speak(spoken, hasFullAccess: hasFullAccess, hasMicrophone: hasMicrophone) { [copy] in copy.cleanup }
        case .done: flow.finish()
        case .cancel: flow.cancel()
        case .language:
            spoken = spoken == .english ? .arabic : .english
            render()
        case .takeOffer: flow.takeOffer()
        case .dismiss:
            flow.dismissProblem()
            flow.dismissOffer()
        }
    }

    private var hasMicrophone: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        AVAudioApplication.shared.recordPermission == .granted
        #endif
    }
}
