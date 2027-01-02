import EhkiCore
import SwiftUI

struct LanguageStep: View {
    let model: AppModel
    @State private var chosen: InterfaceLanguage
    @Environment(\.isNarrow) private var isNarrow

    private let first = [InterfaceLanguage.arabic, .english]
    private var others: [InterfaceLanguage] { InterfaceLanguage.shipped.filter { !first.contains($0) } }

    init(model: AppModel) {
        self.model = model
        _chosen = State(initialValue: .suggested(
            running: AppLanguage.code, onTheMac: Locale.preferredLanguages, isFirstTime: !model.settings.choseLanguage
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView { page }
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.center)
            Palette.line.frame(height: 1)
            HStack {
                Spacer()
                Button { model.firstRun.choose(chosen) } label: { Text(verbatim: chosen.text("Continue")) }
                    .buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
        }
    }

    private var page: some View {
        VStack(spacing: 26) {
            MarkView(form: .large, size: 84).accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(verbatim: "اختار لغتك").font(.system(size: 28, weight: .bold))
                Text(verbatim: "Choose your language").font(.system(size: 17)).foregroundStyle(Palette.dim)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 10) {
                HStack(spacing: 10) { ForEach(first, id: \.self) { button($0, isLarge: true) } }
                    .environment(\.layoutDirection, .rightToLeft)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: isNarrow ? 118 : 128), spacing: 10)], spacing: 10) {
                    ForEach(others, id: \.self) { button($0, isLarge: false) }
                }
            }
            .frame(maxWidth: 560)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private func button(_ language: InterfaceLanguage, isLarge: Bool) -> some View {
        let isChosen = language == chosen
        return Button { chosen = language } label: {
            Text(verbatim: language.ownName)
                .font(.system(size: isLarge ? 20 : 14, weight: isChosen ? .bold : .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(isChosen ? Palette.link : Palette.ink)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: isLarge ? 72 : 42)
                .overlay(alignment: .topLeading) {
                    if isChosen, isLarge {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(Palette.accent).padding(10)
                    }
                }
                .background(isChosen ? Palette.wash : Palette.card, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? Palette.accent : Palette.line, lineWidth: isChosen ? 2 : 1))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

extension InterfaceLanguage {
    static func suggested(running: String, onTheMac languages: [String], isFirstTime: Bool) -> Self {
        if isFirstTime, languages.contains(where: { $0 == "ar" || $0.hasPrefix("ar-") }) { return .arabic }
        return Self(rawValue: running) ?? .english
    }

    func text(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource: rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: key, value: nil, table: nil)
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
