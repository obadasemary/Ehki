#if DEBUG
import AppKit
import ObjectiveC

private extension NSApplication {
    @objc func demoActivate() {}
    @objc func demoActivateIgnoring(_: Bool) {}
    @objc func demoSetPolicy(_: NSApplication.ActivationPolicy) -> Bool { true }
}

private extension NSWindow {
    @objc func demoOrderFront(_: Any?) { orderFrontRegardless() }
    @objc func demoMakeKey() {}
}

extension Demo {
    static var mayTakeFocus: Bool { !isShooting && ProcessInfo.processInfo.environment["EHKI_MOTION"] == nil }

    static func stayBehind() {
        guard !mayTakeFocus else { return }
        replace(NSApplication.self, #selector(NSApplication.activate as (NSApplication) -> () -> Void), #selector(NSApplication.demoActivate))
        replace(NSApplication.self, NSSelectorFromString("activateIgnoringOtherApps:"), #selector(NSApplication.demoActivateIgnoring))
        replace(NSWindow.self, #selector(NSWindow.makeKeyAndOrderFront), #selector(NSWindow.demoOrderFront))
        replace(NSWindow.self, #selector(NSWindow.makeKey as (NSWindow) -> () -> Void), #selector(NSWindow.demoMakeKey))
    }

    static func stayInBackground() {
        NSApp.setActivationPolicy(.prohibited)
        replace(NSApplication.self, #selector(NSApplication.setActivationPolicy), #selector(NSApplication.demoSetPolicy))
    }

    private static func replace(_ type: AnyClass, _ old: Selector, _ new: Selector) {
        guard let old = class_getInstanceMethod(type, old), let new = class_getInstanceMethod(type, new) else { fatalError("\(old)") }
        method_setImplementation(old, method_getImplementation(new))
    }
}
#endif
