import AppKit
import SwiftUI

@MainActor
final class Windows: NSObject, NSWindowDelegate {
    private(set) var main: NSWindow?
    var onShow: (() -> Void)?
    var onClose: (() -> Void)?

    func show(_ model: AppModel, _ page: Page? = nil, overOthers: Bool = false) {
        model.firstRun.windowOpened(at: page)
        if let page { model.navigation.go(to: page) }
        let window = main ?? make(model)
        main = window
        model.history.refresh()
        model.place.present(window, Self.policy(hidesFromDock: model.settings.hidesFromDock, isOpen: true), overOthers)
        onShow?()
    }

    func stepAside(_ model: AppModel) {
        if let main { model.place.hide(main) }
    }

    static func policy(hidesFromDock: Bool, isOpen: Bool) -> NSApplication.ActivationPolicy {
        isOpen && !hidesFromDock ? .regular : .accessory
    }

    func dockChanged(hides: Bool) {
        guard let main else { return }
        NSApp.setActivationPolicy(Self.policy(hidesFromDock: hides, isOpen: true))
        DispatchQueue.main.async { [onShow] in
            NSApp.activate()
            main.makeKeyAndOrderFront(nil)
            onShow?()
        }
    }

    func make(_ model: AppModel) -> NSWindow {
        let window = EhkiWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        let content = NSHostingController(rootView: MainView(model: model).followsAppLanguage().themed(model.settings))
        content.sizingOptions = [.minSize]
        window.contentViewController = content
        window.title = String(localized: "Ehki")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(width: 800, height: 680))
        window.center()
        if model.place.listensToKeys { window.setFrameAutosaveName("Ehki") }
        return window
    }

    func windowWillClose(_: Notification) {
        main?.contentViewController = nil
        main?.delegate = nil
        main = nil
        onClose?()
        NSApp.setActivationPolicy(.accessory)
    }
}

class EhkiWindow: NSWindow {
    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection { NSApplication.shared.userInterfaceLayoutDirection }
}
