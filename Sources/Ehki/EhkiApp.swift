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
            MenuBarLabel(session: delegate.model.session, isMeeting: delegate.model.meetings.isRecording)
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
    let model = Demo.isOn ? Demo.makeModel() : AppModel(place: .real)
    #else
    let model = AppModel(place: .real)
    #endif
    private var hasStarted = false
    private let menuBarSide = MenuBarSide()

    func applicationDidFinishLaunching(_: Notification) {
        menuBarSide.keep(NSApp)
        #if DEBUG
        if Demo.isOn {
            hasStarted = true
            Demo.run(model)
            return
        }
        #endif
        let isQuiet = Launch.isByLogin(NSAppleEventManager.shared().currentAppleEvent)
        Task {
            guard await Launch.takeOver(from: Launch.otherCopies()) else { return NSApp.terminate(nil) }
            if await Moving().start() { return NSApp.terminate(nil) }
            hasStarted = true
            model.start()
            if model.iCloud != nil { NSApp.registerForRemoteNotifications() }
            if !isQuiet, model.windows.main == nil { model.windows.show(model) }
        }
    }

    func application(_: NSApplication, didReceiveRemoteNotification _: [String: Any]) { model.iCloud?.lookAgain(evenIfJustLooked: true) }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        model.windows.show(model)
        return false
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        guard hasStarted else { return .terminateNow }
        Task {
            await model.finishBeforeQuitting()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
