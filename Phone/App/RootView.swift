import SwiftUI
import UIKit

struct RootView: View {
    let model: AppModel
    @State private var isNarrow = true

    var body: some View {
        let _ = AppLanguage.use(model.settings.interfaceLanguage)
        Group {
            if model.firstRun.isShowing { FirstRunPage(model: model) } else { pages }
        }
        .id(model.settings.interfaceLanguage)
        .foregroundStyle(Palette.ink)
        .font(.system(size: 14))
        .environment(\.isNarrow, isNarrow)
        .environment(\.theme, .named(model.settings.theme))
        .environment(\.themeName, model.settings.theme)
        .followsAppLanguage()
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { isNarrow = $0 }
        .background { WindowLook(choice: model.settings.lightOrDark, isArabic: AppLanguage.isArabic) }
    }

    private var pages: some View {
        @Bindable var navigation = model.navigation
        return TabView(selection: $navigation.page) {
            ForEach(Page.allCases, id: \.self) { page in
                Tab(page.title, systemImage: page.symbol, value: page) { content(page).onThePage() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .modifier(Tinted())
        .sheet(isPresented: $navigation.isShowingKeyboardHelp) {
            KeyboardHelp(model: model).environment(\.isNarrow, isNarrow).environment(\.theme, .named(model.settings.theme)).followsAppLanguage()
                .foregroundStyle(Palette.ink).font(.system(size: 14))
        }
    }

    @ViewBuilder
    private func content(_ page: Page) -> some View {
        switch page {
        case .home: HomePage(model: model)
        case .history:
            if let dictation = model.navigation.fixing {
                FixPage(model: model, dictation: dictation).id(dictation.id)
            } else {
                HistoryPage(model: model)
            }
        case .numbers: NumbersPage(model: model)
        case .words: WordsPage(model: model)
        case .settings: SettingsPage(model: model)
        }
    }
}

private struct Tinted: ViewModifier {
    @Environment(\.themeColors) private var colors

    func body(content: Content) -> some View { content.tint(Color(hex: colors.accent)) }
}

extension View {
    func onThePage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.page.ignoresSafeArea())
    }
}

extension EnvironmentValues {
    @Entry var isNarrow = false
}

private struct WindowLook: UIViewRepresentable {
    let choice: LightOrDark
    let isArabic: Bool

    func makeUIView(context _: Context) -> Reader { Reader() }
    func updateUIView(_ view: Reader, context _: Context) { view.look = (choice, isArabic) }

    final class Reader: UIView {
        var look = (LightOrDark.system, false) { didSet { apply() } }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window else { return }
            let style: UIUserInterfaceStyle = switch look.0 {
            case .system: .unspecified
            case .light: .light
            case .dark: .dark
            }
            if window.overrideUserInterfaceStyle != style { window.overrideUserInterfaceStyle = style }
            window.traitOverrides.layoutDirection = look.1 ? .rightToLeft : .leftToRight
            window.semanticContentAttribute = look.1 ? .forceRightToLeft : .forceLeftToRight
        }
    }
}
