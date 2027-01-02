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

extension Theme {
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
