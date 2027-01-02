import SwiftUI

struct MainView: View {
    let model: AppModel

    var body: some View {
        WindowFrame(model: model.firstRun.isShowing ? nil : model) {
            if model.firstRun.isShowing { FirstRunPage(model: model) } else { page }
        }
    }

    @ViewBuilder
    private var page: some View {
        switch model.navigation.page {
        case .home: HomePage(model: model)
        case .meetings: MeetingsPage(model: model)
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
    let model: AppModel?
    @ViewBuilder let content: Content
    @State private var isNarrow = false

    var body: some View {
        HStack(spacing: 0) {
            if let model { Sidebar(model: model, isNarrow: isNarrow) }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 460, minHeight: 420)
        .background(Palette.page.ignoresSafeArea())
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
    let model: AppModel
    let isNarrow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            brand
            ForEach(Page.top, id: \.self, content: item)
            Spacer()
            UpdateOffer(model: model, isNarrow: isNarrow)
            ForEach(Page.bottom, id: \.self, content: item)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .frame(width: isNarrow ? 84 : 180)
        .background(Palette.rail.ignoresSafeArea())
        .overlay(alignment: .trailing) { Palette.line.frame(width: 1).ignoresSafeArea() }
    }

    private var brand: some View {
        HStack(spacing: 9) {
            MarkView(form: .small, size: 27)
            if !isNarrow { Text("Ehki").font(.system(size: 18, weight: .semibold)) }
        }
        .frame(maxWidth: isNarrow ? .infinity : nil)
        .padding(.horizontal, isNarrow ? 0 : 8)
        .padding(.bottom, 12)
        .accessibilityHidden(true)
    }

    private var navigation: Navigation { model.navigation }

    private func item(_ page: Page) -> some View {
        let isChosen = navigation.page == page
        return Button { navigation.go(to: page) } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol).font(.system(size: 15)).frame(width: 20)
                if !isNarrow {
                    Text(page.title).font(.system(size: 14, weight: isChosen ? .semibold : .medium))
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, 10)
            .foregroundStyle(isChosen ? Palette.link : Palette.ink)
            .background(isChosen ? Palette.wash : .clear, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isChosen ? Palette.accent.faded(0.22) : .clear))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(page.title)
        .accessibilityLabel(page.title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
