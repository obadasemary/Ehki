import AppKit
import EhkiCore

@MainActor
enum FocusedField {
    static func place() -> TypingPlace {
        guard let app = NSWorkspace.shared.frontmostApplication else { return TypingPlace() }
        let pid = app.processIdentifier
        let isPrivate = pid == getpid() ? Task { false } : Task.detached(priority: .userInitiated) { isPassword(in: pid) }
        return TypingPlace(appName: app.localizedName, appBundleID: app.bundleIdentifier, isPrivate: isPrivate)
    }

    private nonisolated static func isPassword(in pid: pid_t) -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if (session?["kCGSSessionSecureInputPID"] as? NSNumber)?.int32Value == pid { return true }
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.5)
        guard let focused = value(root, kAXFocusedUIElementAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        return value(focused as! AXUIElement, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
    }

    private nonisolated static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
}
