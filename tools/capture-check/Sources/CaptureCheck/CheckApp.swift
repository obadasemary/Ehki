import AppKit
import CaptureHardware
import CaptureKit
import SwiftUI
#if LISTENER
import Listener
#endif

@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.count > 2, arguments[1].hasPrefix("--") {
            Task {
                await Synthetic.run(arguments[1], URL(filePath: arguments[2]), Array(arguments.dropFirst(3)))
                exit(0)
            }
            RunLoop.main.run()
        } else {
            CheckApp.main()
        }
    }

    static func listener() async -> (any Listening)? {
        #if LISTENER
        guard let folder = Bundle.main.resourceURL?.appending(path: "Listener") else { return nil }
        return try? TinyListener(folder: folder)
        #else
        return nil
        #endif
    }
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate {
    private let demo = CommandLine.arguments.contains("--demo")
    private(set) lazy var model = demo
        ? CheckModel(
            backend: FakeBackend(audible: true),
            home: FileManager.default.temporaryDirectory.appending(path: "capture-check-demo-\(UUID().uuidString)"), listener: { nil })
        : CheckModel(
            backend: MacBackend(), home: URL.applicationSupportDirectory.appending(path: "io.github.obadasemary.capture-check"),
            listener: Main.listener)

    func applicationDidFinishLaunching(_: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [model] _ in
            MainActor.assumeIsolated { _ = Task { await model.stop("sleep") } }
        }
        if demo { Task { await Synthetic.demo(model) } }
    }

    func applicationShouldTerminate(_ app: NSApplication) -> NSApplication.TerminateReply {
        guard model.phase == .recording else { return .terminateNow }
        Task {
            await model.stop("quit")
            app.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}

struct CheckApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate

    var body: some Scene {
        Window("تجربة التسجيل", id: "check") { CheckView(model: delegate.model) }
        MenuBarExtra(isInserted: .constant(delegate.model.phase == .recording)) {
            Button("وقّف التسجيل") { Task { await delegate.model.stop() } }
        } label: {
            Label("بيسجل", systemImage: "record.circle.fill").labelStyle(.titleAndIcon)
        }
    }
}
