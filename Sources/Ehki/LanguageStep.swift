import EhkiCore
import SwiftUI

struct LanguageStep: View {
    let model: AppModel
    @Environment(\.isNarrow) private var isNarrow

    private let first = [InterfaceLanguage.arabic, .english]
    private var others: [InterfaceLanguage] { InterfaceLanguage.shipped.filter { !first.contains($0) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                MarkView(form: .large, size: 84).accessibilityHidden(true)
                VStack(spacing: 6) {
                    Text(verbatim: "اختار لغتك").font(.system(size: 28, weight: .bold))
                    Text(verbatim: "Choose your language").font(.system(size: 17)).foregroundStyle(Palette.dim)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                VStack(spacing: 10) {
                    HStack(spacing: 10) { ForEach(first, id: \.self) { button($0, isMain: true) } }
                        .environment(\.layoutDirection, .rightToLeft)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: isNarrow ? 118 : 128), spacing: 10)], spacing: 10) {
                        ForEach(others, id: \.self) { button($0, isMain: false) }
                    }
                }
                .frame(maxWidth: 560)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
    }

    private func button(_ language: InterfaceLanguage, isMain: Bool) -> some View {
        Button { model.firstRun.choose(language) } label: {
            Text(verbatim: language.ownName)
                .font(.system(size: isMain ? 20 : 14, weight: isMain ? .semibold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: isMain ? 72 : 42)
                .background(Palette.card, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isMain ? Palette.accent : Palette.line, lineWidth: isMain ? 1.5 : 1))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct ThemeStep: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            PageView(title: "Choose your look") {
                LookSettings(settings: model.settings)
                Text("You can change it later in Settings.").font(.system(size: 13)).foregroundStyle(Palette.dim)
            }
            .frame(maxWidth: 628, maxHeight: .infinity)
            .padding(.top, 20)
            Palette.line.frame(height: 1)
            HStack {
                Button("Back") { model.firstRun.chooseLanguageAgain() }.buttonStyle(.ehki)
                Spacer()
                Button("Continue") { model.firstRun.chooseLook() }.buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
        }
    }
}

struct LanguageButton: View {
    let model: AppModel

    var body: some View {
        Button { model.firstRun.chooseLanguageAgain() } label: {
            Label { Text(verbatim: InterfaceLanguage(rawValue: AppLanguage.code)?.ownName ?? "English") } icon: { Image(systemName: "globe") }
        }
        .buttonStyle(.ehkiSmall)
        .accessibilityLabel("Ehki’s language")
    }
}
