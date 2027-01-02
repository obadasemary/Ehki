import AppKit
import SwiftUI

extension LightOrDark {
    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

private struct Themed: ViewModifier {
    let settings: AppSettings
    let isAlwaysDark: Bool
    @State private var isVisible = true

    func body(content: Content) -> some View {
        let shown = content.environment(\.theme, .named(settings.theme)).environment(\.themeName, settings.theme)
            .environment(\.isWindowVisible, isVisible)
        if isAlwaysDark {
            shown.environment(\.colorScheme, .dark).background(WindowReader(choice: .dark, isVisible: $isVisible))
        } else {
            shown.background(WindowReader(choice: settings.lightOrDark, isVisible: $isVisible))
        }
    }
}

private struct WindowReader: NSViewRepresentable {
    let choice: LightOrDark
    @Binding var isVisible: Bool

    func makeNSView(context _: Context) -> ReaderView { ReaderView() }

    func updateNSView(_ view: ReaderView, context _: Context) {
        view.onVisible = { if isVisible != $0 { isVisible = $0 } }
        view.choice = choice
    }

    final class ReaderView: NSView {
        var choice = LightOrDark.system { didSet { apply() } }
        var onVisible: ((Bool) -> Void)?
        private var watching: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
            watching.map(NotificationCenter.default.removeObserver)
            watching = window.map { window in
                NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) {
                    [weak self] _ in MainActor.assumeIsolated { self?.report() }
                }
            }
            guard window != nil else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.report()
            }
        }

        private func report() {
            guard let window else { return }
            onVisible?(window.occlusionState.contains(.visible))
        }

        private func apply() {
            guard let window, window.appearance?.name != choice.appearance?.name else { return }
            window.appearance = choice.appearance
        }
    }
}

extension View {
    func themed(_ settings: AppSettings, isAlwaysDark: Bool = false) -> some View {
        modifier(Themed(settings: settings, isAlwaysDark: isAlwaysDark))
    }
}
