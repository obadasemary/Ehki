import EhkiKeyboard
import UIKit

struct Look {
    let light: ThemeColors
    let dark: ThemeColors

    init(_ copy: KeyboardCopy) {
        let theme = Theme.named(copy.theme.flatMap(ThemeName.init) ?? .standard)
        light = theme.light
        dark = theme.dark
    }

    func color(_ part: @escaping @Sendable (ThemeColors) -> Int) -> UIColor {
        let (light, dark) = (part(light), part(dark))
        return UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(cgColor: MarkInk.color(hex))
        }
    }

    func colors(_ traits: UITraitCollection) -> ThemeColors { traits.userInterfaceStyle == .dark ? dark : light }
}

enum Words {
    static func text(_ key: String) -> String { AppLanguage.bundle.localizedString(forKey: key, value: nil, table: nil) }
}

final class MarkPicture: UIView {
    var look: Look { didSet { setNeedsDisplay() } }

    init(look: Look) {
        self.look = look
        super.init(frame: .zero)
        isOpaque = false
        isAccessibilityElement = false
        contentMode = .redraw
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: MarkPicture, _) in view.setNeedsDisplay() }
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func draw(_: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let colors = look.colors(traitCollection)
        context.translateBy(x: bounds.midX, y: bounds.midY)
        let scale = min(bounds.width, bounds.height) / 92
        context.scaleBy(x: scale, y: scale)
        context.markSolid(MarkInk(english: colors.english, blend: colors.blend, arabic: colors.arabic, voice: colors.voice, isSharp: true))
        context.markBars(MarkShape.threeBars, width: 5.4, color: MarkInk.color(colors.voice))
    }
}

final class LevelPicture: UIView {
    private static let bars: [CGFloat] = [0.35, 0.7, 1, 0.55, 0.3]
    var level = 0.0 { didSet { setNeedsDisplay() } }

    init() {
        super.init(frame: .zero)
        isOpaque = false
        contentMode = .redraw
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    override func draw(_: CGRect) {
        tintColor.setFill()
        for (index, bar) in Self.bars.enumerated() {
            let height = max(5, bounds.height * bar * (0.2 + 0.8 * level))
            let x = bounds.midX + CGFloat(index - 2) * 9 - 2.5
            UIBezierPath(roundedRect: CGRect(x: x, y: bounds.midY - height / 2, width: 5, height: height), cornerRadius: 2.5).fill()
        }
    }
}
