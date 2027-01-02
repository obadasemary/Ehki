enum LightOrDark: String, CaseIterable {
    case system
    case light
    case dark
}

struct ThemeColors: Equatable {
    let page, rail, card, line, ink, dim, accent: Int
    let link, wash, voice, english, blend, arabic: Int
    let glow, danger, warning, warningWash, good: Int
}

struct Theme: Equatable {
    let light: ThemeColors
    let dark: ThemeColors
}
