import SwiftUI
import UIKit

@main
struct EhkiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: delegate.model)
        }
        .onChange(of: phase) {
            switch phase {
            case .active: delegate.model.becameActive()
            case .background: delegate.model.wentAway()
            default: break
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    let model: AppModel = {
        #if DEBUG && targetEnvironment(simulator)
        Demo.model() ?? AppModel()
        #elseif EHKI_CHECK
        Check.model() ?? AppModel()
        #else
        AppModel()
        #endif
    }()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        model.start()
        if model.iCloud != nil { application.registerForRemoteNotifications() }
        return true
    }

    func applicationDidReceiveMemoryWarning(_: UIApplication) { model.memoryIsShort() }

    func applicationWillTerminate(_: UIApplication) { model.willExit() }

    func application(_: UIApplication, didReceiveRemoteNotification _: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        await model.lookInICloud()
        return .newData
    }
}
