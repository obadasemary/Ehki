import AppKit
import SwiftUI

extension ThemeName {
    var title: Text {
        switch self {
        case .nabra: Text("Nabra")
        case .sand: Text("Sand")
        case .solarized: Text(verbatim: "Solarized")
        case .hibiscus: Text("Hibiscus")
        case .ink: Text("Ink")
        }
    }
}

enum LightOrDark: String, CaseIterable {
    case system
    case light
    case dark

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

struct ThemeColors: Equatable {
    let page, rail, card, line, ink, dim, accent: Int
    let link, wash, voice, english, blend, arabic: Int
    let glow, danger, warning, warningWash, good: Int
}

struct Theme: Equatable {
    let light: ThemeColors
    let dark: ThemeColors

    func colors(_ scheme: ColorScheme) -> ThemeColors { scheme == .dark ? dark : light }
}

extension Color {
    init(hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension EnvironmentValues {
    @Entry var theme = Theme.named(.standard)
    @Entry var themeName = ThemeName.standard

    var themeColors: ThemeColors { theme.colors(colorScheme) }
}

struct ThemeColor: ShapeStyle {
    private let hex: @Sendable (EnvironmentValues) -> Int?
    private var strength = 1.0

    init(_ color: KeyPath<ThemeColors, Int> & Sendable) {
        hex = { $0.themeColors[keyPath: color] }
    }

    init(_ hex: @escaping @Sendable (EnvironmentValues) -> Int?) { self.hex = hex }

    static let clear = ThemeColor { _ in nil }

    func resolve(in environment: EnvironmentValues) -> Color {
        hex(environment).map { strength < 1 ? Color(hex: $0).opacity(strength) : Color(hex: $0) } ?? .clear
    }

    func faded(_ strength: Double) -> ThemeColor {
        var color = self
        color.strength = strength
        return color
    }
}

extension ThemeColor: View {
    var body: some View { Rectangle().fill(self) }
}

enum Palette {
    static let page = ThemeColor(\.page)
    static let rail = ThemeColor(\.rail)
    static let card = ThemeColor(\.card)
    static let line = ThemeColor { $0.colorSchemeContrast == .increased ? $0.themeColors.ink : $0.themeColors.line }
    static let edge = ThemeColor { $0.colorSchemeContrast == .increased ? $0.themeColors.ink : nil }
    static let ink = ThemeColor(\.ink)
    static let dim = ThemeColor { $0.colorSchemeContrast == .increased ? $0.themeColors.ink : $0.themeColors.dim }
    static let accent = ThemeColor(\.accent)
    static let link = ThemeColor(\.link)
    static let wash = ThemeColor(\.wash)
    static let english = ThemeColor(\.english)
    static let arabic = ThemeColor(\.arabic)
    static let glow = ThemeColor { $0.colorSchemeContrast == .increased ? nil : $0.themeColors.glow }
    static let danger = ThemeColor(\.danger)
    static let warning = ThemeColor(\.warning)
    static let warningWash = ThemeColor(\.warningWash)
    static let good = ThemeColor(\.good)
}

private struct Themed: ViewModifier {
    let settings: AppSettings
    let isAlwaysDark: Bool
    @State private var isVisible = true

    func body(content: Content) -> some View {
        let shown = content.environment(\.theme, .named(settings.theme)).environment(\.themeName, settings.theme)
            .environment(\.isWindowVisible, isVisible)
        if isAlwaysDark {
            shown.environment(\.colorScheme, .dark).background(WindowReader(choice: .dark, isVisible: $isVisible))
        } else {
            shown.background(WindowReader(choice: settings.lightOrDark, isVisible: $isVisible))
        }
    }
}

private struct WindowReader: NSViewRepresentable {
    let choice: LightOrDark
    @Binding var isVisible: Bool

    func makeNSView(context _: Context) -> ReaderView { ReaderView() }

    func updateNSView(_ view: ReaderView, context _: Context) {
        view.onVisible = { if isVisible != $0 { isVisible = $0 } }
        view.choice = choice
    }

    final class ReaderView: NSView {
        var choice = LightOrDark.system { didSet { apply() } }
        var onVisible: ((Bool) -> Void)?
        private var watching: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            watching.map(NotificationCenter.default.removeObserver)
            watching = window.map { window in
                NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) {
                    [weak self] _ in MainActor.assumeIsolated { self?.report() }
                }
            }
            guard window != nil else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.report()
            }
        }

        private func report() {
            guard let window else { return }
            onVisible?(window.occlusionState.contains(.visible))
        }

        private func apply() {
            guard let window, window.appearance?.name != choice.appearance?.name else { return }
            window.appearance = choice.appearance
        }
    }
}

extension View {
    func themed(_ settings: AppSettings, isAlwaysDark: Bool = false) -> some View {
        modifier(Themed(settings: settings, isAlwaysDark: isAlwaysDark))
    }
}
