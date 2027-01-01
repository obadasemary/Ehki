import SwiftUI

struct MainView: View {
    let model: AppModel

    var body: some View {
        WindowFrame(navigation: model.firstRun.isShowing ? nil : model.navigation) {
            if model.firstRun.isShowing { FirstRunPage(model: model) } else { page }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch model.navigation.page {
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

struct WindowFrame<Content: View>: View {
    let navigation: Navigation?
    @ViewBuilder let content: Content
    @State private var isNarrow = false

    var body: some View {
        HStack(spacing: 0) {
            if let navigation { Sidebar(navigation: navigation, isNarrow: isNarrow) }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 460, minHeight: 420)
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .font(.system(size: 14))
        .environment(\.isNarrow, isNarrow)
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { isNarrow = $0 }
    }
}

extension EnvironmentValues {
    @Entry var isNarrow = false
}

private struct Sidebar: View {
    let navigation: Navigation
    let isNarrow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Page.top, id: \.self, content: item)
            Spacer()
            ForEach(Page.bottom, id: \.self, content: item)
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .frame(width: isNarrow ? 84 : 176)
        .background(Palette.sidebar.ignoresSafeArea())
        .overlay(alignment: .trailing) { Palette.line.frame(width: 1).ignoresSafeArea() }
    }

    private func item(_ page: Page) -> some View {
        let isChosen = navigation.page == page
        return Button { navigation.go(to: page) } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol).font(.system(size: 15)).frame(width: 20)
                if !isNarrow {
                    Text(page.title).font(.system(size: 14, weight: .medium))
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, 9)
            .background(isChosen ? Palette.card : .clear, in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(isChosen ? Palette.line : .clear))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(page.title)
        .accessibilityLabel(page.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
