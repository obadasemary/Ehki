import AppKit
import Carbon.HIToolbox
import EhkiCore
import os

@MainActor
final class TextInserter: Inserting {
    private struct Target {
        let process: InsertionProcess
        let name: String
        let kind: InsertionAppKind
        let element: AXUIElement?
        let field: InsertionField?
        let window: AXUIElement?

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
    private var target: Target?
    private var kinds: [URL: InsertionAppKind] = [:]
    private var unconfirmedApps: Set<String> = []

    init() {
        AXUIElementSetMessagingTimeout(system, 0.5)
    }

    func rememberTarget() {
        target = focusedTarget()
    }

    func insert(_ text: String) async -> InsertionResult {
        guard let target, let now = focusedTarget() else { return refuse(.noTarget, name: target?.name) }
        let check = InsertionCheck(
            kind: now.kind,
            sameApp: target.process.pid == now.process.pid,
            sameWindow: Self.same(target.window, now.window),
            sameField: Self.same(target.element, now.element) ?? false,
            remembered: target.field,
            current: now.field,
            secureInputBlocks: Self.secureInput().blocks(now.process)
        )
        if let refusal = check.refusal { return refuse(refusal, name: now.name) }
        if now.isOwnApp { return insertIntoOwnField(text, name: now.name) }
        if !unconfirmedApps.contains(now.name), let element = now.element, now.field?.isNativeText(in: now.kind) == true {
            switch await write(text, into: element) {
            case let .done(result):
                record(.accessibility, result, name: now.name)
                return result
            case .unconfirmed:
                unconfirmedApps.insert(now.name)
                return refuse(.unconfirmed, name: now.name)
            case .notSupported:
                break
            }
        }
        guard paste(text) else { return refuse(.noKeyEvents, name: now.name) }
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
        if NSApp.keyWindow != nil {
            return Target(
                process: Self.process(getpid()), name: Bundle.main.bundleIdentifier ?? "app.ehki", kind: .unrecognised,
                element: nil, field: nil, window: nil
            )
        }
        let focused = Self.element(system, kAXFocusedApplicationAttribute).flatMap(Self.owner)
        let elementOwner = Self.element(system, kAXFocusedUIElementAttribute).flatMap(Self.owner).map(Self.process)
        let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return InsertionFocus.app(focused: focused, elementOwner: elementOwner, frontmost: frontmost).map(describe)
    }

    private func describe(_ pid: pid_t) -> Target {
        let app = NSRunningApplication(processIdentifier: pid)
        let root = AXUIElementCreateApplication(pid)
        let element = Self.element(root, kAXFocusedUIElementAttribute)
        return Target(
            process: Self.process(pid),
            name: app?.bundleIdentifier ?? "pid \(pid)",
            kind: kind(of: app),
            element: element,
            field: element.map { element in
                InsertionField(
                    role: Self.string(element, kAXRoleAttribute),
                    subrole: Self.string(element, kAXSubroleAttribute),
                    attributes: Self.names(of: element)
                )
            },
            window: Self.element(root, kAXFocusedWindowAttribute)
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
        guard let field = NSApp.keyWindow?.firstResponder as? NSTextView, field.isEditable else { return refuse(.notEditable, name: name) }
        guard !(field.delegate is NSSecureTextField) else { return refuse(.passwordField, name: name) }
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

    private func paste(_ text: String) -> Bool {
        let source = CGEventSource(stateID: .privateState)
        let events = [true, false].compactMap { CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: $0) }
        guard events.count == 2 else { return false }
        let board = NSPasteboard.general
        let saved = Self.canRead(board) ? Self.copy(of: board) : nil
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        let change = board.changeCount
        for event in events {
            event.flags = .maskCommand
            event.post(tap: .cghidEventTap)
        }
        if let saved {
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                guard board.changeCount == change else { return }
                board.clearContents()
                board.writeObjects(saved)
            }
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

    private static func canRead(_ board: NSPasteboard) -> Bool {
        guard #available(macOS 15.4, *) else { return true }
        return board.accessBehavior == .alwaysAllow || board.accessBehavior == .default
    }

    private static func copy(of board: NSPasteboard) -> [NSPasteboardItem] {
        (board.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }

    private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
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
