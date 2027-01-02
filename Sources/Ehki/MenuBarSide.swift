import AppKit

@MainActor
final class MenuBarSide {
    private var watching: [NSObjectProtocol] = []
    private var menu: NSKeyValueObservation?

    static func direction(systemLanguages: [String]) -> NSUserInterfaceLayoutDirection {
        guard let first = systemLanguages.first else { return .leftToRight }
        return Locale.Language(identifier: first).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    static var system: NSUserInterfaceLayoutDirection {
        direction(systemLanguages: UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? [])
    }

    func keep(_ app: NSApplication) {
        Self.turn(app.mainMenu)
        menu = app.observe(\.mainMenu) { app, _ in MainActor.assumeIsolated { Self.turn(app.mainMenu) } }
        for name in [NSApplication.willBecomeActiveNotification, NSApplication.didBecomeActiveNotification] {
            watching.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { Self.turn(NSApp.mainMenu) }
            })
        }
    }

    static func turn(_ menu: NSMenu?) {
        if menu?.userInterfaceLayoutDirection != system { menu?.userInterfaceLayoutDirection = system }
    }
}
