import AppKit
import EhkiCore
import SwiftUI

enum Palette {
    static let background = color(0xF7F8FA, 0x191C23)
    static let sidebar = color(0xECEFF3, 0x13161C)
    static let card = color(0xFFFFFF, 0x22262F)
    static let line = color(0xDCE1E9, 0x343A47)
    static let ink = color(0x1A1E27, 0xE9ECF2)
    static let dim = color(0x596273, 0xA3ABBA)
    static let voice = color(0xE39B32, 0xE39B32)
    static let voiceText = color(0x8F5400, 0xF1B65E)
    static let voiceBackground = color(0xFBF0DE, 0x3A2D18)
    static let danger = color(0xCF3434, 0xFF6F66)
    static let warning = color(0x7A4300, 0xF4C482)
    static let warningBackground = color(0xFBEBD9, 0x3B2C18)
    static let good = color(0x1E7145, 0x76CC9C)
    static let on = color(0x1E7145, 0x3B8F61)

    private static func color(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        })
    }
}

enum AppLanguage {
    static let code = Bundle.main.preferredLocalizations.first ?? "en"
    static let isArabic = code == "ar"

    static let locale: Locale = {
        var parts = Locale.Components(locale: .current)
        parts.languageComponents = Locale.Language.Components(identifier: code)
        parts.numberingSystem = Locale.NumberingSystem("latn")
        return Locale(components: parts)
    }()
}

extension View {
    func followsAppLanguage() -> some View {
        environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
            .environment(\.locale, AppLanguage.locale)
    }

    func card(padding: CGFloat = 14) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
    }
}

struct EhkiButtonStyle: ButtonStyle {
    enum Kind { case plain, main, danger }

    var kind = Kind.plain
    var isSmall = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isSmall ? 12 : 13, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(kind == .main ? Palette.background : kind == .danger ? Palette.danger : Palette.ink)
            .padding(.horizontal, isSmall ? 9 : 13)
            .frame(minHeight: isSmall ? 26 : 32)
            .background(kind == .main ? Palette.ink : Palette.card, in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(kind == .main ? Palette.ink : Palette.line))
            .opacity(isEnabled ? configuration.isPressed ? 0.7 : 1 : 0.4)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == EhkiButtonStyle {
    static var ehki: EhkiButtonStyle { EhkiButtonStyle() }
    static var ehkiMain: EhkiButtonStyle { EhkiButtonStyle(kind: .main) }
    static var ehkiSmall: EhkiButtonStyle { EhkiButtonStyle(isSmall: true) }
    static var ehkiDanger: EhkiButtonStyle { EhkiButtonStyle(kind: .danger, isSmall: true) }
}

struct PageView<Actions: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(title).font(.system(size: 21, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    actions
                }
                .frame(minHeight: 32)
                content
            }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

extension PageView where Actions == EmptyView {
    init(title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.init(title: title, actions: { EmptyView() }, content: content)
    }
}

struct SectionTitle: View {
    let title: Text

    init(_ title: LocalizedStringKey) { self.title = Text(title) }
    init(_ title: Text) { self.title = title }

    var body: some View {
        title.font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.dim).padding(.top, 4).padding(.bottom, -6)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Notice<Actions: View>: View {
    let text: Text
    @ViewBuilder let actions: Actions

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                message.fixedSize()
                Spacer(minLength: 10)
                actions
            }
            VStack(alignment: .leading, spacing: 8) {
                message.fixedSize(horizontal: false, vertical: true)
                HStack { actions }
            }
        }
        .buttonStyle(.ehkiSmall)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.warningBackground, in: .rect(cornerRadius: 9))
    }

    private var message: some View {
        Label { text } icon: { Image(systemName: "exclamationmark.triangle") }
            .font(.system(size: 13)).foregroundStyle(Palette.warning)
    }
}

extension Notice where Actions == EmptyView {
    init(_ text: Text) { self.init(text: text) { EmptyView() } }
}

struct EmptyMessage: View {
    let symbol: String
    let title: Text
    let detail: Text

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(Palette.voice).accessibilityHidden(true)
            title.font(.system(size: 15, weight: .semibold))
            detail.font(.system(size: 13)).foregroundStyle(Palette.dim).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .card()
    }
}

struct Spoken: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: TextDirection.isolated(text)).accessibilityLabel(Text(verbatim: text))
    }
}

struct Rows<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Palette.line.frame(height: 1) }
                    row.padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .card(padding: 0)
    }
}

struct LevelStrip: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                Capsule().fill(Palette.voice).frame(width: 3, height: 3 + CGFloat(level.loudness) * 23)
            }
        }
        .frame(height: 26)
        .animation(.easeOut(duration: 0.08), value: levels)
        .accessibilityHidden(true)
    }
}
