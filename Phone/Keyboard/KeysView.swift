import EhkiKeyboard
import UIKit

final class KeysView: UIView {
    var onPress: ((Key, String?) -> Void)?
    var look: Look { didSet { paint() } }
    let globe = UIButton(type: .system)
    private var typing = Typing(alphabet: .arabic)
    private var caps: [KeyCap] = []
    private var rows: [[Key]] = []
    private var held: [UITouch: KeyCap] = [:]
    private var waiting: Task<Void, Never>?
    private var others: OthersView?

    init(look: Look) {
        self.look = look
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        globe.setImage(UIImage(systemName: "globe"), for: .normal)
        globe.accessibilityLabel = Words.text("Next keyboard")
        globe.layer.cornerRadius = 6
        addSubview(globe)
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    func show(_ typing: Typing, showsGlobe: Bool) {
        self.typing = typing
        let rows = typing.rows(showsGlobe: showsGlobe)
        if rows != self.rows {
            letGo()
            self.rows = rows
            caps.forEach { $0.removeFromSuperview() }
            caps = rows.joined().filter { $0 != .globe }.map { key in
                let cap = KeyCap(key: key)
                cap.onActivate = { [weak self] in self?.onPress?(key, nil) }
                addSubview(cap)
                return cap
            }
            globe.isHidden = !showsGlobe
            setNeedsLayout()
        }
        paint()
    }

    private func paint() {
        caps.forEach { $0.paint(typing, look) }
        globe.backgroundColor = look.color(\.wash)
        globe.tintColor = look.color(\.ink)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !rows.isEmpty else { return }
        let height = bounds.height / CGFloat(rows.count)
        let widest = CGFloat(rows.dropLast().map(\.count).max() ?? 10)
        let unit = bounds.width / widest
        let gap = bounds.width > 600 ? 5.0 : 3.0
        var found: [Key: [CGRect]] = [:]
        for (index, row) in rows.enumerated() {
            let widths = widths(of: row, unit: unit, isLast: index == rows.count - 1)
            var x = (bounds.width - widths.reduce(0, +)) / 2
            for (key, width) in zip(row, widths) {
                let frame = CGRect(x: x, y: CGFloat(index) * height, width: width, height: height).insetBy(dx: gap, dy: gap + 1.5)
                found[key, default: []].append(frame)
                x += width
            }
        }
        for cap in caps { cap.frame = found[cap.key]?.first ?? .zero }
        globe.frame = found[.globe]?.first ?? .zero
    }

    private func widths(of row: [Key], unit: CGFloat, isLast: Bool) -> [CGFloat] {
        if isLast {
            let side = min(bounds.width * 0.13, 110)
            let used = CGFloat(row.count - 2) * side + side * 1.6
            return row.map { $0 == .space ? bounds.width - used : $0 == .enter ? side * 1.6 : side }
        }
        let letters = row.filter { if case .letter = $0 { true } else { false } }.count
        let special = row.count - letters
        guard special > 0 else { return row.map { _ in unit } }
        let wide = min(unit * 1.5, max(unit, (bounds.width - CGFloat(letters) * unit) / CGFloat(special)))
        let letter = special == 2 && letters < 7 ? (bounds.width - wide * 2) / CGFloat(letters) : unit
        return row.map { if case .letter = $0 { letter } else { wide } }
    }

    private func cap(near point: CGPoint) -> KeyCap? {
        func distance(_ frame: CGRect) -> CGFloat {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
        }
        return caps.min { distance($0.frame) < distance($1.frame) }.flatMap { distance($0.frame) < 24 ? $0 : nil }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent?) {
        for touch in touches {
            held.keys.forEach { end($0) }
            guard let cap = cap(near: touch.location(in: self)) else { continue }
            UIDevice.current.playInputClick()
            hold(touch, cap)
            if cap.key == .delete { onPress?(.delete, nil) }
        }
    }

    private func hold(_ touch: UITouch, _ cap: KeyCap) {
        held[touch] = cap
        cap.isPressed = true
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            if cap.key == .delete {
                while !Task.isCancelled {
                    onPress?(.delete, nil)
                    try? await Task.sleep(for: .milliseconds(90))
                }
            } else if case let .letter(letter) = cap.key {
                let choices = KeyRows.others(of: letter).map { self.typing.shown($0) }
                if !choices.isEmpty { showOthers(choices, over: cap) }
            }
        }
    }

    private func showOthers(_ choices: [String], over cap: KeyCap) {
        let view = OthersView([typing.shown(cap.letter ?? "")] + choices, look: look)
        let width = CGFloat(view.choices.count) * max(38, cap.bounds.width)
        let x = min(max(4, cap.frame.midX - width / 2), bounds.width - width - 4)
        view.frame = CGRect(x: x, y: cap.frame.minY - cap.bounds.height - 6, width: width, height: cap.bounds.height + 4)
        addSubview(view)
        others = view
    }

    override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent?) {
        for touch in touches {
            guard let now = held[touch] else { continue }
            let point = touch.location(in: self)
            if let others {
                others.choose(at: convert(point, to: others).x)
                continue
            }
            guard now.key != .delete, let next = cap(near: point), next !== now, next.key != .delete else { continue }
            now.isPressed = false
            hold(touch, next)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent?) { touches.forEach { end($0) } }

    override func touchesCancelled(_: Set<UITouch>, with _: UIEvent?) { letGo() }

    private func end(_ touch: UITouch) {
        guard let cap = held.removeValue(forKey: touch) else { return }
        waiting?.cancel()
        cap.isPressed = false
        let choice = others?.choice
        others?.removeFromSuperview()
        others = nil
        if cap.key != .delete { onPress?(cap.key, choice) }
    }

    func letGo() {
        waiting?.cancel()
        held.values.forEach { $0.isPressed = false }
        held = [:]
        others?.removeFromSuperview()
        others = nil
    }
}

final class KeyCap: UIView {
    let key: Key
    var onActivate: (() -> Void)?
    var isPressed = false { didSet { alpha = isPressed ? 0.45 : 1 } }
    private let label = UILabel()
    private let picture = UIImageView()

    var letter: String? { if case let .letter(letter) = key { letter } else { nil } }

    init(key: Key) {
        self.key = key
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = 6
        layer.cornerCurve = .continuous
        layer.shadowOpacity = 0.2
        layer.shadowRadius = 0
        layer.shadowOffset = CGSize(width: 0, height: 1)
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        picture.contentMode = .center
        addSubview(label)
        addSubview(picture)
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func accessibilityActivate() -> Bool {
        onActivate?()
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 2)
        picture.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
    }

    func paint(_ typing: Typing, _ look: Look) {
        let isLetter = letter != nil || key == .space
        backgroundColor = look.color(isLetter ? \.card : \.wash)
        label.textColor = look.color(\.ink)
        picture.tintColor = look.color(\.ink)
        let big = traitCollection.userInterfaceIdiom == .pad
        label.font = .systemFont(ofSize: letter != nil ? (big ? 26 : 23) : (big ? 18 : 15), weight: .regular)
        var symbol: String?
        switch key {
        case let .letter(letter):
            label.text = typing.shown(letter)
            accessibilityLabel = typing.shown(letter)
        case .shift:
            symbol = switch typing.shift {
            case .off: "shift"
            case .once: "shift.fill"
            case .locked: "capslock.fill"
            }
            accessibilityLabel = Words.text("Shift")
        case .delete:
            symbol = "delete.left"
            accessibilityLabel = Words.text("Delete")
        case let .page(page):
            label.text = switch page {
            case .letters: typing.alphabet == .arabic ? "ا ب ج" : "ABC"
            case .numbers: "123"
            case .symbols: "#+="
            }
            accessibilityLabel = Words.text(page == .letters ? "Letters" : page == .numbers ? "Numbers" : "Symbols")
        case .alphabet:
            label.text = typing.alphabet == .arabic ? "EN" : "ع"
            accessibilityLabel = typing.alphabet == .arabic ? "English" : "العربية"
        case .space:
            label.text = typing.alphabet == .arabic ? "العربية" : "English"
            label.textColor = look.color(\.dim)
            accessibilityLabel = Words.text("Space")
        case .enter:
            symbol = "return"
            accessibilityLabel = Words.text("Return")
        case .globe: break
        }
        picture.image = symbol.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: big ? 20 : 17)) }
    }
}

private final class OthersView: UIView {
    let choices: [String]
    private(set) var choice: String
    private let labels: [UILabel]
    private let look: Look

    init(_ choices: [String], look: Look) {
        self.choices = choices
        self.look = look
        choice = choices.count > 1 ? choices[1] : choices[0]
        labels = choices.map { text in
            let label = UILabel()
            label.text = text.unicodeScalars.allSatisfy { $0.properties.generalCategory == .nonspacingMark } ? "ـ" + text : text
            label.textAlignment = .center
            label.font = .systemFont(ofSize: 23)
            label.layer.cornerRadius = 6
            label.clipsToBounds = true
            return label
        }
        super.init(frame: .zero)
        backgroundColor = look.color(\.card)
        layer.cornerRadius = 8
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 2)
        labels.forEach(addSubview)
        paint()
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width / CGFloat(labels.count)
        for (index, label) in labels.enumerated() {
            label.frame = CGRect(x: CGFloat(index) * width, y: 0, width: width, height: bounds.height).insetBy(dx: 2, dy: 3)
        }
    }

    func choose(at x: CGFloat) {
        let index = min(max(0, Int(x / max(1, bounds.width) * CGFloat(choices.count))), choices.count - 1)
        guard choices[index] != choice else { return }
        choice = choices[index]
        paint()
    }

    private func paint() {
        for (text, label) in zip(choices, labels) {
            label.backgroundColor = look.color(text == choice ? \.accent : \.card)
            label.textColor = look.color(text == choice ? \.page : \.ink)
        }
    }
}
