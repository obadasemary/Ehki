import EhkiCore
import EhkiKeyboard
import UIKit

final class TopBar: UIView {
    enum Tap { case speak, done, cancel, language, takeOffer, dismiss }

    var onTap: ((Tap) -> Void)?
    var look: Look { didSet { mark.look = look; shown = nil } }
    private let mark: MarkPicture
    private let level = LevelPicture()
    private let time = UILabel()
    private let message = UILabel()
    private let row = UIStackView()
    private let language = UIButton()
    private let main = UIButton()
    private let side = UIButton()
    private let middle = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var mainTap = Tap.speak
    private var sideTap = Tap.cancel
    private var announced: SpeakFlow.Phase?
    private var shown: Shown?

    init(look: Look) {
        self.look = look
        mark = MarkPicture(look: look)
        super.init(frame: .zero)
        row.spacing = 8
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        middle.spacing = 10
        middle.alignment = .center
        message.font = .systemFont(ofSize: 15, weight: .medium)
        message.numberOfLines = 2
        message.adjustsFontSizeToFitWidth = true
        message.minimumScaleFactor = 0.75
        time.font = .monospacedDigitSystemFont(ofSize: 14, weight: .regular)
        [spinner, level, time, message].forEach(middle.addArrangedSubview)
        [mark, language, side, middle, main].forEach(row.addArrangedSubview)
        main.setContentCompressionResistancePriority(.required, for: .horizontal)
        side.setContentCompressionResistancePriority(.required, for: .horizontal)
        language.setContentCompressionResistancePriority(.required, for: .horizontal)
        main.addAction(UIAction { [weak self] _ in self.map { $0.onTap?($0.mainTap) } }, for: .touchUpInside)
        side.addAction(UIAction { [weak self] _ in self.map { $0.onTap?($0.sideTap) } }, for: .touchUpInside)
        language.addAction(UIAction { [weak self] _ in self?.onTap?(.language) }, for: .touchUpInside)
        main.accessibilityIdentifier = "speak"
        side.accessibilityIdentifier = "cancel"
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 5), row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
            mark.widthAnchor.constraint(equalToConstant: 34), mark.heightAnchor.constraint(equalToConstant: 34),
            level.widthAnchor.constraint(equalToConstant: 52), level.heightAnchor.constraint(equalToConstant: 30),
            main.heightAnchor.constraint(equalTo: row.heightAnchor), side.heightAnchor.constraint(equalTo: row.heightAnchor),
            language.heightAnchor.constraint(equalTo: row.heightAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    private struct Shown: Equatable {
        let phase: SpeakFlow.Phase
        let offer: UUID?
        let spoken: SpokenLanguage
        let language: String
    }

    func show(_ flow: SpeakFlow, language spoken: SpokenLanguage) {
        let isReady = flow.phase == .ready
        let offer = isReady ? flow.offer : nil
        let isListening = flow.phase == .listening
        level.level = flow.level
        time.text = Duration.seconds(flow.seconds).formatted(.time(pattern: .minuteSecond).locale(AppLanguage.locale))
        let now = Shown(phase: flow.phase, offer: offer?.id, spoken: spoken, language: AppLanguage.code)
        guard now != shown else { return }
        shown = now
        mark.isHidden = !isReady || offer != nil
        language.isHidden = mark.isHidden
        level.isHidden = !isListening
        level.tintColor = look.color(\.accent)
        time.isHidden = !isListening
        time.textColor = look.color(\.dim)
        message.textColor = look.color(\.ink)
        message.textAlignment = .natural
        spinner.color = look.color(\.accent)
        flow.phase == .starting || flow.phase == .writing ? spinner.startAnimating() : spinner.stopAnimating()
        dress(language, title: Words.text(spoken == .english ? "English" : "Arabic"), symbol: "waveform", back: \.wash, front: \.link)
        language.accessibilityLabel = Words.text("Language you speak") + ": " + Words.text(spoken == .english ? "English" : "Arabic")
        switch flow.phase {
        case .ready:
            if let offer {
                say(TextDirection.isolated(offer.text))
                button(main, .takeOffer, "Put the text here", "text.insert", \.accent, \.page)
                button(side, .dismiss, nil, "xmark", \.wash, \.ink, name: "Dismiss")
            } else {
                say(nil)
                button(main, .speak, "Speak", "mic.fill", \.accent, \.page)
                side.isHidden = true
            }
        case .starting, .listening:
            say(isListening ? nil : Words.text("Starting…"))
            button(main, .done, "Done", "checkmark", \.accent, \.page)
            main.isHidden = !isListening
            button(side, .cancel, "Cancel", nil, \.wash, \.ink)
        case .writing:
            say(Words.text("Writing…"))
            main.isHidden = true
            button(side, .cancel, "Cancel", nil, \.wash, \.ink)
        case let .failed(problem):
            say(Words.text(Self.message(problem)))
            button(main, .speak, "Try again", nil, \.accent, \.page)
            button(side, .dismiss, nil, "xmark", \.wash, \.ink, name: "Dismiss")
        }
        main.setContentHuggingPriority(isReady && offer == nil ? .defaultLow : .required, for: .horizontal)
        middle.isHidden = isReady && offer == nil
        if announced != flow.phase {
            announced = flow.phase
            if case .failed = flow.phase { UIAccessibility.post(notification: .announcement, argument: message.text) }
        }
    }

    private static func message(_ problem: SpeakFlow.Problem) -> String {
        switch problem {
        case .needsFullAccess: "To speak, allow Full Access for Ehki in Settings."
        case .needsMicrophone: "Open Ehki and allow the microphone, then come back."
        case .cannotStart: "Open Ehki, then come back."
        case .nothingHeard: "No speech heard"
        case .listenerFailed: "Could not turn this into text"
        }
    }

    private func say(_ text: String?) {
        message.text = text
        message.isHidden = text == nil
    }

    private func button(
        _ button: UIButton, _ tap: Tap, _ title: String?, _ symbol: String?, _ back: @escaping @Sendable (ThemeColors) -> Int,
        _ front: @escaping @Sendable (ThemeColors) -> Int, name: String? = nil
    ) {
        if button === main { mainTap = tap } else { sideTap = tap }
        button.isHidden = false
        dress(button, title: title.map(Words.text), symbol: symbol, back: back, front: front)
        button.accessibilityLabel = (title ?? name).map(Words.text)
    }

    private func dress(
        _ button: UIButton, title: String?, symbol: String?, back: @escaping @Sendable (ThemeColors) -> Int, front: @escaping @Sendable (ThemeColors) -> Int
    ) {
        var look = UIButton.Configuration.filled()
        look.cornerStyle = .capsule
        look.baseBackgroundColor = self.look.color(back)
        look.baseForegroundColor = self.look.color(front)
        look.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14)
        look.image = symbol.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)) }
        look.imagePadding = 6
        look.attributedTitle = title.map { AttributedString($0, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 16, weight: .semibold)])) }
        look.titleLineBreakMode = .byTruncatingTail
        button.configuration = look
    }
}
