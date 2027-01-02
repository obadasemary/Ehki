import AppKit
import Carbon

@MainActor
enum Launch {
    struct Copy {
        var quit: () -> Void
        var isGone: () -> Bool
        var bringForward: () -> Void
    }

    static func isByLogin(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    static func takeOver(from others: [Copy], within limit: Duration = .seconds(30)) async -> Bool {
        for other in others { other.quit() }
        let deadline = ContinuousClock.now + limit
        while let other = others.first(where: { !$0.isGone() }) {
            guard ContinuousClock.now < deadline else {
                other.bringForward()
                return false
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    static func otherCopies() -> [Copy] {
        guard let id = Bundle.main.bundleIdentifier else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .map { app in
                Copy(quit: { app.terminate() }, isGone: { app.isTerminated }, bringForward: { app.activate() })
            }
    }
}
