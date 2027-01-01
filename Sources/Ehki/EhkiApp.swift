import AppKit
import SwiftUI

@main
struct EhkiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        InterfaceLanguage.forgetRemoved(in: .standard)
        guard AppLanguage.isArabic else { return }
        let defaults = UserDefaults.standard
        let rightToLeft: [String: Any] = ["AppleTextDirection": true, "NSForceRightToLeftWritingDirection": true]
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments.merging(rightToLeft) { $1 }, forName: UserDefaults.argumentDomain)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: delegate.model)
        } label: {
            Image(systemName: delegate.model.session.isBusy ? "waveform.circle.fill" : "waveform")
                .accessibilityLabel("Ehki")
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { delegate.model.windows.show(delegate.model, .settings) }.keyboardShortcut(",")
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    #if DEBUG
    let model = Demo.isOn ? Demo.makeModel() : AppModel()
    #else
    let model = AppModel()
    #endif

    func applicationDidFinishLaunching(_: Notification) {
        #if DEBUG
        if Demo.isOn {
            Demo.run(model)
            return
        }
        #endif
        model.start()
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        model.windows.show(model)
        return false
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await model.finishBeforeQuitting()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
