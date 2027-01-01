import AppKit
import SwiftUI

@MainActor
final class Windows: NSObject, NSWindowDelegate {
    private(set) var main: NSWindow?

    func show(_ model: AppModel, _ page: Page? = nil) {
        if let page { model.navigation.go(to: page) }
        let window = main ?? make(model)
        main = window
        model.history.refresh()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func make(_ model: AppModel) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        let content = NSHostingController(rootView: MainView(model: model).followsAppLanguage())
        content.sizingOptions = [.minSize]
        window.contentViewController = content
        window.title = String(localized: "Ehki")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 860, height: 620))
        window.center()
        if model.place.listensToKeys { window.setFrameAutosaveName("Ehki") }
        return window
    }

    func windowWillClose(_: Notification) {
        main?.contentViewController = nil
        main?.delegate = nil
        main = nil
        NSApp.setActivationPolicy(.accessory)
    }
}
