import SwiftUI

struct LookSettings: View {
    let settings: AppSettings

    var body: some View {
        @Bindable var settings = settings
        Rows {
            VStack(alignment: .leading, spacing: 6) {
                Text("Theme").accessibilityHidden(true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 10)], spacing: 10) {
                    ForEach(ThemeName.allCases, id: \.self, content: preview)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Theme")
            }
            Setting(title: "Light or dark", detail: detail) {
                Segments(title: "Light or dark", selection: $settings.lightOrDark, choices: [
                    (.system, Text("Match the Mac")), (.light, Text("Light")), (.dark, Text("Dark")),
                ])
            }
        }
    }

    private var detail: LocalizedStringKey? {
        #if os(macOS)
        "The Dock icon follows the theme, not this choice."
        #else
        nil
        #endif
    }

    private func preview(_ name: ThemeName) -> some View {
        let isChosen = settings.theme == name
        return Button { settings.theme = name } label: {
            VStack(spacing: 5) {
                HStack(spacing: 0) {
                    ThemePreview().environment(\.colorScheme, .light)
                    ThemePreview().environment(\.colorScheme, .dark)
                }
                .environment(\.theme, .named(name))
                .clipShape(.rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.ink.faded(0.18)))
                .accessibilityHidden(true)
                name.title.font(.system(size: 13, weight: isChosen ? .bold : .medium)).foregroundStyle(isChosen ? Palette.link : Palette.ink)
            }
            .padding(.horizontal, 6)
            .padding(.top, 6)
            .padding(.bottom, 5)
            .frame(maxWidth: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? Palette.accent : .clear, lineWidth: 2))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private struct ThemePreview: View {
    var body: some View {
        HStack(spacing: 0) {
            Palette.rail.frame(width: 7)
            Palette.line.frame(width: 1)
            VStack(spacing: 4) {
                MarkView(form: .small, size: 30)
                line(0.7, 0.8)
                line(0.6, 0.35)
                line(0.5, 0.35)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: 74)
        .background(Palette.page)
    }

    private func line(_ width: Double, _ strength: Double) -> some View {
        Capsule().fill(Palette.ink.faded(strength)).frame(width: 38 * width, height: 3)
    }
}
