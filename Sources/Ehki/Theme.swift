import AppKit
import EhkiCore
import SwiftUI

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
            .background(Palette.card, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line))
    }

    func field(isFocused: Bool = false) -> some View {
        background(Palette.card, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isFocused ? Palette.accent : Palette.line))
            .background {
                if isFocused { RoundedRectangle(cornerRadius: 10.5).fill(Palette.accent.faded(0.3)).padding(-3) }
            }
    }

    func inset() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.page, in: .rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.line))
    }
}

struct EhkiButtonStyle: ButtonStyle {
    enum Kind { case plain, main, danger }

    var kind = Kind.plain
    var isSmall = false
    var isRound = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: isSmall ? 12.5 : 13, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(kind == .main ? Palette.page : kind == .danger ? Palette.danger : Palette.ink)
            .padding(.horizontal, isSmall ? 10 : 14)
            .frame(minHeight: isSmall ? 26 : 32)
            .background(kind == .main ? Palette.ink : Palette.card, in: .rect(cornerRadius: corner))
            .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(kind == .main ? .clear : Palette.line))
            .opacity(isEnabled ? configuration.isPressed ? 0.7 : 1 : 0.4)
            .contentShape(.rect)
    }

    private var corner: CGFloat { isRound ? 13 : isSmall ? 7 : 8 }
}

extension ButtonStyle where Self == EhkiButtonStyle {
    static var ehki: EhkiButtonStyle { EhkiButtonStyle() }
    static var ehkiMain: EhkiButtonStyle { EhkiButtonStyle(kind: .main) }
    static var ehkiSmall: EhkiButtonStyle { EhkiButtonStyle(isSmall: true) }
    static var ehkiRound: EhkiButtonStyle { EhkiButtonStyle(isSmall: true, isRound: true) }
    static var ehkiRoundMain: EhkiButtonStyle { EhkiButtonStyle(kind: .main, isSmall: true, isRound: true) }
    static var ehkiDanger: EhkiButtonStyle { EhkiButtonStyle(kind: .danger, isSmall: true) }
}

struct PageView<Actions: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    var body: some View {
        PageScroll {
            HStack {
                Text(title).font(.system(size: 22, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                actions
            }
            .frame(minHeight: 34)
            .padding(.bottom, 4)
            content
        }
    }
}

struct PageScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 26)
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
        title.font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.dim).padding(.top, 10).padding(.bottom, -2).padding(.horizontal, 2)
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
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Palette.warningWash, in: .rect(cornerRadius: 12))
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
    var detail: Text?

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(Palette.accent).accessibilityHidden(true)
            title.font(.system(size: 15, weight: .semibold))
            detail?.font(.system(size: 13)).foregroundStyle(Palette.dim).multilineTextAlignment(.center)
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
                    row.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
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
                Capsule().fill(Palette.accent).frame(width: 3, height: 3 + CGFloat(level.loudness) * 23)
            }
        }
        .frame(height: 26)
        .animation(.easeOut(duration: 0.08), value: levels)
        .accessibilityHidden(true)
    }
}
