import AppKit
import Carbon.HIToolbox
import EhkiCore
import os

@MainActor
final class TextInserter: Inserting {
    private struct Target {
        let process: InsertionProcess
        let name: String
        let label: String?
        let bundleID: String?
        let kind: InsertionAppKind
        let element: AXUIElement?
        var field: InsertionField?
        let window: AXUIElement?
        let privacy: InsertionPrivacy
        let takesText: Bool

        var isOwnApp: Bool { process.pid == getpid() }
    }

    private enum Route: String {
        case ownField
        case accessibility
        case paste
    }

    private enum WriteOutcome {
        case done(InsertionResult)
        case notSupported
        case unconfirmed
    }

    private static let confirmationTime = Duration.milliseconds(800)

    private let log = Logger(subsystem: "app.ehki", category: "insertion")
    private let system = AXUIElementCreateSystemWide()
    private let ownWindow: () -> NSWindow?
    private var target: Target?
    private(set) var lastPlace = TypingPlace()
    private let clipboard = ClipboardLoan()
    private var kinds: [URL: InsertionAppKind] = [:]
    private var unconfirmedApps: Set<String> = []

    init(ownWindow: @escaping () -> NSWindow? = { NSApp.keyWindow }) {
        self.ownWindow = ownWindow
        AXUIElementSetMessagingTimeout(system, 0.5)
    }

    func rememberTarget() {
        target = focusedTarget()
        guard let target else { return }
        lastPlace = TypingPlace(
            appName: target.label, appBundleID: target.bundleID, isPrivate: target.privacy.isPrivate, takesText: target.takesText, spot: Self.spot(of: target)
        )
    }

    func isInPrivatePlace() -> Bool {
        _ = focusedTarget()
        return lastPlace.isPrivate
    }

    func waitUntilDone() async {
        await clipboard.waitUntilReturned()
    }

    func insert(_ text: String) async -> InsertionResult {
        let now = focusedTarget()
        guard let remembers = target, var now else { return refuse(.noTarget, name: target?.name) }
        guard now.takesText else { return refuse(.notEditable, name: now.name) }
        let target = remembers.takesText ? remembers : now
        var remembered = target.field
        let sameField = now.isOwnApp || Self.same(target.element, now.element) ?? false
        if !sameField, now.kind != .terminal, let before = target.element, let after = now.element {
            remembered?.isInPage = Self.isInPage(before)
            now.field?.isInPage = Self.isInPage(after)
        }
        let check = InsertionCheck(
            kind: now.kind,
            sameApp: target.process.pid == now.process.pid,
            sameWindow: Self.same(target.window, now.window),
            sameField: sameField,
            remembered: remembered,
            current: now.field,
            privacy: now.privacy
        )
        if let refusal = check.refusal { return refuse(refusal, name: now.name) }
        let text = InsertionText.fitted(text, kind: now.kind, field: now.field)
        if now.isOwnApp { return insertIntoOwnField(text, name: now.name) }
        if !unconfirmedApps.contains(now.name), let element = now.element, now.field?.isNativeText(in: now.kind) == true {
            switch await write(text, into: element) {
            case let .done(result):
                record(.accessibility, result, name: now.name)
                return result
            case .unconfirmed:
                unconfirmedApps.insert(now.name)
                _ = refuse(.unconfirmed, name: now.name)
                return .unconfirmed
            case .notSupported:
                break
            }
        }
        guard paste(text, for: InsertionText.clipboardWait(kind: now.kind, field: now.field)) else { return refuse(.noKeyEvents, name: now.name) }
        record(.paste, .pasted, name: now.name)
        return .pasted
    }

    private func refuse(_ reason: InsertionRefusal, name: String?) -> InsertionResult {
        log.notice("refused reason=\(reason.rawValue, privacy: .public) app=\(name ?? "none", privacy: .public)")
        return .refused
    }

    private func record(_ route: Route, _ result: InsertionResult, name: String) {
        log.notice("route=\(route.rawValue, privacy: .public) result=\(String(describing: result), privacy: .public) app=\(name, privacy: .public)")
    }

    private func focusedTarget() -> Target? {
        let found = findTarget()
        let privacy = found?.privacy ?? InsertionPrivacy(field: nil, secureInput: Self.secureInput(), target: nil)
        lastPlace = TypingPlace(appName: found?.label, appBundleID: found?.bundleID, isPrivate: privacy.isPrivate, takesText: found?.takesText ?? false)
        return found
    }

    private func findTarget() -> Target? {
        if let window = ownWindow() {
            let editor = window.firstResponder as? NSTextView
            let field = editor.map { editor in
                InsertionField(
                    role: editor.isFieldEditor ? kAXTextFieldRole : kAXTextAreaRole,
                    subrole: editor.delegate is NSSecureTextField ? kAXSecureTextFieldSubrole : nil, attributes: []
                )
            }
            let process = Self.process(getpid())
            return Target(
                process: process, name: Bundle.main.bundleIdentifier ?? "app.ehki", label: NSRunningApplication.current.localizedName,
                bundleID: Bundle.main.bundleIdentifier, kind: .unrecognised, element: nil, field: field, window: nil,
                privacy: InsertionPrivacy(field: field, secureInput: Self.secureInput(), target: process), takesText: editor?.isEditable == true
            )
        }
        let focused = Self.element(system, kAXFocusedApplicationAttribute).flatMap(Self.owner)
        let elementOwner = Self.element(system, kAXFocusedUIElementAttribute).flatMap(Self.owner).map(Self.process)
        let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let isKnown = InsertionFocus.isKnown(focused: focused, elementOwner: elementOwner)
        return InsertionFocus.app(focused: focused, elementOwner: elementOwner, frontmost: frontmost).map { describe($0, isKnown: isKnown) }
    }

    private func describe(_ pid: pid_t, isKnown: Bool) -> Target {
        let app = NSRunningApplication(processIdentifier: pid)
        let root = AXUIElementCreateApplication(pid)
        let answers = Self.answers(root)
        let element = answers ? Self.element(root, kAXFocusedUIElementAttribute) : nil
        let field = element.map { element in
            let attributes = Self.names(of: element)
            return InsertionField(
                role: Self.string(element, kAXRoleAttribute),
                subrole: Self.string(element, kAXSubroleAttribute),
                attributes: attributes,
                domIdentifier: attributes.contains("AXDOMIdentifier") ? Self.string(element, "AXDOMIdentifier") : nil,
                domClasses: attributes.contains("AXDOMClassList") ? Self.value(element, "AXDOMClassList") as? [String] ?? [] : []
            )
        }
        let process = Self.process(pid)
        return Target(
            process: process,
            name: app?.bundleIdentifier ?? "pid \(pid)",
            label: app?.localizedName,
            bundleID: app?.bundleIdentifier,
            kind: kind(of: app),
            element: element,
            field: field,
            window: answers ? Self.element(root, kAXFocusedWindowAttribute) : nil,
            privacy: InsertionPrivacy(field: field, secureInput: Self.secureInput(), target: process, isTargetKnown: isKnown),
            takesText: field?.takesText(in: kind(of: app)) ?? (app?.bundleIdentifier != "com.apple.finder")
        )
    }

    private func kind(of app: NSRunningApplication?) -> InsertionAppKind {
        guard let bundle = app?.bundleURL else { return .unrecognised }
        if let known = kinds[bundle] { return known }
        let frameworks = bundle.appending(path: "Contents/Frameworks")
        let kind = InsertionAppKind(bundleID: app?.bundleIdentifier) { folder in
            (try? FileManager.default.contentsOfDirectory(atPath: frameworks.appending(path: folder).path)) ?? []
        }
        kinds[bundle] = kind
        return kind
    }

    private func insertIntoOwnField(_ text: String, name: String) -> InsertionResult {
        guard let field = ownWindow()?.firstResponder as? NSTextView, field.isEditable else { return refuse(.notEditable, name: name) }
        field.insertText(text, replacementRange: field.selectedRange())
        record(.ownField, .inserted, name: name)
        return .inserted
    }

    private func write(_ text: String, into element: AXUIElement) async -> WriteOutcome {
        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &settable) == .success, settable.boolValue,
              let before = Self.number(element, kAXNumberOfCharactersAttribute)
        else { return .notSupported }
        let write = InsertionWrite(before: before, selected: Self.selectedCount(element) ?? 0, written: text.utf16.count)
        let reply = AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, text as CFString)
        if InsertionWrite.mayPaste(afterError: reply.rawValue) { return .notSupported }
        return await Task {
            let clock = ContinuousClock()
            let deadline = clock.now + Self.confirmationTime
            while true {
                let count = Self.number(element, kAXNumberOfCharactersAttribute)
                if let result = write.result(count: count, selected: Self.selectedCount(element)) { return .done(result) }
                guard clock.now < deadline else { return .unconfirmed }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }.value
    }

    private func paste(_ text: String, for wait: Duration) -> Bool {
        let source = CGEventSource(stateID: .privateState)
        let events = [true, false].compactMap { CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: $0) }
        guard events.count == 2 else { return false }
        clipboard.lend(text, for: wait)
        for event in events {
            event.flags = .maskCommand
            event.setIntegerValueField(.eventSourceUserData, value: KeyMonitor.ownEvent)
            event.post(tap: .cghidEventTap)
        }
        return true
    }

    private static func secureInput() -> InsertionSecureInput {
        guard IsSecureEventInputEnabled() else { return .off }
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return .on(owner: (session?["kCGSSessionSecureInputPID"] as? Int32).map(process))
    }

    private static func process(_ pid: pid_t) -> InsertionProcess {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return InsertionProcess(pid: pid, path: length > 0 ? String(decoding: buffer.prefix(Int(length)), as: UTF8.self) : nil)
    }

    private static func owner(_ element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }

    private static func same(_ first: AXUIElement?, _ second: AXUIElement?) -> Bool? {
        guard let first, let second else { return nil }
        return CFEqual(first, second)
    }

    private static func selectedCount(_ element: AXUIElement) -> Int? {
        string(element, kAXSelectedTextAttribute)?.utf16.count
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func answers(_ app: AXUIElement) -> Bool {
        var role: CFTypeRef?
        return AXUIElementCopyAttributeValue(app, kAXRoleAttribute as CFString, &role) != .cannotComplete
    }

    private static func isInPage(_ element: AXUIElement) -> Bool? {
        let deadline = ContinuousClock.now + .milliseconds(300)
        var next: AXUIElement? = element
        while let current = next, ContinuousClock.now < deadline {
            switch string(current, kAXRoleAttribute) {
            case "AXWebArea": return true
            case kAXWindowRole, kAXApplicationRole: return false
            case nil: return nil
            default: next = Self.element(current, kAXParentAttribute)
            }
        }
        return nil
    }

    private static func spot(of target: Target) -> TypingSpot {
        let field = target.element.flatMap(frame)
        return TypingSpot(
            caret: target.element.flatMap(caret).flatMap { caret in field.map { $0.insetBy(dx: -4, dy: -4).intersects(caret) } == false ? nil : caret },
            field: target.field?.isText == true ? field : nil, window: target.window.flatMap(frame)
        )
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = value(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let extent = value(element, kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size),
              size.width > 1, size.height > 1
        else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func caret(_ element: AXUIElement) -> CGRect? {
        guard let range = value(element, kAXSelectedTextRangeAttribute) else { return nil }
        var bounds: CFTypeRef?
        var rect = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID(), AXValueGetValue(bounds as! AXValue, .cgRect, &rect),
              rect.height > 4, rect.height < 120
        else { return nil }
        return rect
    }

    private static func element(_ element: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = value(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func string(_ element: AXUIElement, _ name: String) -> String? {
        value(element, name) as? String
    }

    private static func number(_ element: AXUIElement, _ name: String) -> Int? {
        value(element, name) as? Int
    }

    private static func names(of element: AXUIElement) -> [String] {
        var names: CFArray?
        return AXUIElementCopyAttributeNames(element, &names) == .success ? names as? [String] ?? [] : []
    }
}
