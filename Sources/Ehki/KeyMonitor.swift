import AppKit
import os

final class KeyMonitor: @unchecked Sendable {
    enum Key: Sendable {
        case holdDown
        case holdUp
        case escape
        case other
    }

    static let ownEvent: Int64 = 0x45686B69

    private struct State {
        var choices: Set<HoldKeyChoice>
        var held: HoldKeyChoice?
        var isDown: Bool { held != nil }
        var takesEscape = false
        var tap: CFMachPort?
        var thread: TapThread?
    }

    private let state: OSAllocatedUnfairLock<State>
    private let isPressed: @Sendable (HoldKeyChoice) -> Bool
    private let send: @Sendable (Key, TimeInterval) -> Void

    init(
        choices: Set<HoldKeyChoice>, isPressed: @escaping @Sendable (HoldKeyChoice) -> Bool = KeyMonitor.isReallyPressed,
        send: @escaping @Sendable (Key, TimeInterval) -> Void
    ) {
        state = OSAllocatedUnfairLock(uncheckedState: State(choices: choices))
        self.isPressed = isPressed
        self.send = send
    }

    var isRunning: Bool { state.withLockUnchecked { $0.tap }.map(CGEvent.tapIsEnabled) ?? false }

    var takesEscape: Bool {
        get { state.withLock { $0.takesEscape } }
        set { state.withLock { $0.takesEscape = newValue } }
    }

    var held: HoldKeyChoice? { state.withLock { $0.held } }

    func choose(_ choices: Set<HoldKeyChoice>) {
        state.withLock {
            $0.choices = choices
            $0.held = nil
        }
    }

    func restart() {
        removeTap()
        if addTap() { checkHeldKey() } else { release() }
    }

    func stop() {
        removeTap()
        release()
    }

    func checkHeldKey() {
        if let held, !isPressed(held) { release() }
    }

    private func release() {
        let wasDown = state.withLock { state in
            defer { state.held = nil }
            return state.isDown
        }
        if wasDown { tell(.holdUp) }
    }

    private func addTap() -> Bool {
        let mask = 1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context, event.getIntegerValueField(.eventSourceUserData) != KeyMonitor.ownEvent else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<KeyMonitor>.fromOpaque(context).takeUnretainedValue()
            let swallow = monitor.receive(type, code: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags)
            return swallow ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: CGEventMask(mask),
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        guard let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            CFMachPortInvalidate(tap)
            return false
        }
        let thread = TapThread(source: source) { withExtendedLifetime(self) {} }
        state.withLockUnchecked {
            $0.tap = tap
            $0.thread = thread
        }
        return true
    }

    private func removeTap() {
        let (tap, thread) = state.withLockUnchecked { state in
            defer { (state.tap, state.thread) = (nil, nil) }
            return (state.tap, state.thread)
        }
        if let tap { CFMachPortInvalidate(tap) }
        thread?.stop()
    }

    func receive(_ type: CGEventType, code: Int64, flags: CGEventFlags) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap = state.withLockUnchecked({ $0.tap }) { CGEvent.tapEnable(tap: tap, enable: true) }
            checkHeldKey()
            return false
        case .keyDown:
            let (isDown, takesEscape) = state.withLock { ($0.isDown, $0.takesEscape) }
            if code == 53 {
                guard isDown || takesEscape else { return false }
                tell(.escape)
                return true
            }
            if isDown { tell(.other) }
            return false
        case .flagsChanged:
            if let key = state.withLock({ Self.change(&$0, code: code, flags: flags) }) { tell(key) }
            return false
        default:
            return false
        }
    }

    private static func change(_ state: inout State, code: Int64, flags: CGEventFlags) -> Key? {
        if let held = state.held {
            guard code == held.keyCode else { return .other }
            guard flags.rawValue & held.flag == 0 else { return nil }
            state.held = nil
            return .holdUp
        }
        guard let choice = state.choices.first(where: { $0.keyCode == code }), flags.rawValue & choice.flag != 0 else { return nil }
        let others: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]
        guard flags.intersection(others.subtracting(choice.family)).isEmpty else { return nil }
        state.held = choice
        return .holdDown
    }

    private func tell(_ key: Key) {
        send(key, ProcessInfo.processInfo.systemUptime)
    }

    static func isReallyPressed(_ choice: HoldKeyChoice) -> Bool {
        CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(choice.keyCode))
            || !CGEventSource.flagsState(.combinedSessionState).intersection(choice.family).isEmpty
    }
}

final class TapThread: @unchecked Sendable {
    private let source: CFRunLoopSource
    private let loop = OSAllocatedUnfairLock<CFRunLoop?>(uncheckedState: nil)

    init(source: CFRunLoopSource, ended: @escaping @Sendable () -> Void) {
        self.source = source
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            let current = CFRunLoopGetCurrent()
            CFRunLoopAddSource(current, self.source, .commonModes)
            loop.withLockUnchecked { $0 = current }
            ready.signal()
            while CFRunLoopSourceIsValid(self.source) { CFRunLoopRunInMode(.defaultMode, 1e9, false) }
            ended()
        }
        thread.name = "ehki.keys"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    func stop() {
        CFRunLoopSourceInvalidate(source)
        loop.withLockUnchecked { $0 }.map(CFRunLoopStop)
    }
}
