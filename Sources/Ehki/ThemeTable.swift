extension Theme {
    static func named(_ name: ThemeName) -> Theme {
        switch name {
        case .nabra: Theme(
            light: ThemeColors(
                page: 0xF6F8FC, rail: 0xEAEEF7, card: 0xFFFFFF, line: 0xDAE0EC, ink: 0x171B2E, dim: 0x566079, accent: 0x4560E0,
                link: 0x3A52CC, wash: 0xE3E9FD, voice: 0x232654, english: 0x008FC4, blend: 0x4B6BE8, arabic: 0x8B35DE,
                glow: 0xB9CBFF, danger: 0xC42B3A, warning: 0x7A4300, warningWash: 0xFBEBD3, good: 0x1B6E48
            ),
            dark: ThemeColors(
                page: 0x0F1526, rail: 0x0B101E, card: 0x18203A, line: 0x2B3557, ink: 0xEEF2FF, dim: 0xA4B0CF, accent: 0x6E8DFF,
                link: 0xA3B9FF, wash: 0x243056, voice: 0xF0FBFF, english: 0x3FE3FF, blend: 0x86AEFF, arabic: 0xB77BFF,
                glow: 0x3F63D8, danger: 0xFF8A8A, warning: 0xF4C482, warningWash: 0x3A2D1B, good: 0x7FD6A8
            )
        )
        case .sand: Theme(
            light: ThemeColors(
                page: 0xFAF3E7, rail: 0xF1E5D1, card: 0xFFFCF6, line: 0xE5D5BA, ink: 0x33231A, dim: 0x70594A, accent: 0xB8572B,
                link: 0x98431C, wash: 0xF7E1CB, voice: 0x4A2C1C, english: 0x2F7396, blend: 0x9A6A62, arabic: 0xC2542B,
                glow: 0xF5C998, danger: 0xB3261E, warning: 0x744600, warningWash: 0xF8E3B8, good: 0x3E6B35
            ),
            dark: ThemeColors(
                page: 0x211812, rail: 0x19120D, card: 0x2E221A, line: 0x4B392C, ink: 0xFBEFDD, dim: 0xCBB299, accent: 0xE58A55,
                link: 0xF5B084, wash: 0x47301F, voice: 0xFFF4E2, english: 0x7CC4E6, blend: 0xD2A79A, arabic: 0xF58A55,
                glow: 0xA85A2C, danger: 0xFF9A8C, warning: 0xF5CB7A, warningWash: 0x43321A, good: 0xA9CF92
            )
        )
        case .solarized: Theme(
            light: ThemeColors(
                page: 0xFDF6E3, rail: 0xF6EEDA, card: 0xFDF6E3, line: 0xD8D1BC, ink: 0x073642, dim: 0x586E75, accent: 0x268BD2,
                link: 0x1B6DA8, wash: 0xEEE8D5, voice: 0x073642, english: 0x268BD2, blend: 0x6C71C4, arabic: 0xD33682,
                glow: 0xEEE8D5, danger: 0xC02A27, warning: 0x7F5F00, warningWash: 0xEEE8D5, good: 0x5E6C00
            ),
            dark: ThemeColors(
                page: 0x002B36, rail: 0x00232D, card: 0x002B36, line: 0x1F4C58, ink: 0xEEE8D5, dim: 0x93A1A1, accent: 0x268BD2,
                link: 0x5DB0EA, wash: 0x073642, voice: 0xFDF6E3, english: 0x268BD2, blend: 0x6C71C4, arabic: 0xD33682,
                glow: 0x0E5468, danger: 0xFF8580, warning: 0xE0B030, warningWash: 0x073642, good: 0xA9BC1F
            )
        )
        case .hibiscus: Theme(
            light: ThemeColors(
                page: 0xFDF3F4, rail: 0xF8E4E8, card: 0xFFFFFF, line: 0xEED2D9, ink: 0x35101F, dim: 0x7B5060, accent: 0xC22458,
                link: 0xA81B4A, wash: 0xFBDFE6, voice: 0x4B1029, english: 0xD9691A, blend: 0xD04A3C, arabic: 0xB81D5E,
                glow: 0xFFC0CC, danger: 0xA8201A, warning: 0x7A4300, warningWash: 0xFCE6CC, good: 0x2D6B4A
            ),
            dark: ThemeColors(
                page: 0x230B16, rail: 0x1A0710, card: 0x341322, line: 0x552438, ink: 0xFFEEF1, dim: 0xD9AAB8, accent: 0xF0588A,
                link: 0xFF9DBB, wash: 0x561B34, voice: 0xFFF3EE, english: 0xFFA85C, blend: 0xFF7F74, arabic: 0xFF5F97,
                glow: 0xA32456, danger: 0xFF9C90, warning: 0xF8C67E, warningWash: 0x472A18, good: 0x97D3AD
            )
        )
        case .ink: Theme(
            light: ThemeColors(
                page: 0xFAFAFA, rail: 0xEFEFF0, card: 0xFFFFFF, line: 0xDCDCDE, ink: 0x141415, dim: 0x5B5B61, accent: 0x2B2B2E,
                link: 0x141415, wash: 0xE7E7E9, voice: 0x141415, english: 0x1F5FD6, blend: 0x85528C, arabic: 0xE03A24,
                glow: 0xE0E0E4, danger: 0xB92318, warning: 0x714400, warningWash: 0xF6EAD2, good: 0x22693F
            ),
            dark: ThemeColors(
                page: 0x151516, rail: 0x0E0E0F, card: 0x202022, line: 0x3A3A3D, ink: 0xF5F5F6, dim: 0xABABB2, accent: 0x8A8A94,
                link: 0xF5F5F6, wash: 0x343437, voice: 0xFFFFFF, english: 0x6FA3FF, blend: 0xB48AAE, arabic: 0xFF6E57,
                glow: 0x48484E, danger: 0xFF9085, warning: 0xF2C572, warningWash: 0x382E1D, good: 0x8CCBA0
            )
        )
        }
    }
}
