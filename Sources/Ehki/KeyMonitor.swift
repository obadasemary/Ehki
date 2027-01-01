import AppKit
import os

final class KeyMonitor: @unchecked Sendable {
    enum Key: Equatable, Sendable {
        case holdDown(SpeakingKeys)
        case holdUp
        case escape
        case other
        case click
    }

    static let ownEvent: Int64 = 0x45686B69

    private struct State {
        var choices: [SpeakingKeys]
        var held: SpeakingKeys?
        var pressed: Set<ModifierKey> = []
        var taken: Int64?
        var isTyping = false
        var isPaused = false
        var isDown: Bool { held != nil }
        var takesEscape = false
        var tap: CFMachPort?
        var thread: TapThread?
    }

    private let state: OSAllocatedUnfairLock<State>
    private let isPressed: @Sendable (SpeakingKeys) -> Bool
    private let send: @Sendable (Key, TimeInterval) -> Void

    init(
        choices: [SpeakingKeys], isPressed: @escaping @Sendable (SpeakingKeys) -> Bool = KeyMonitor.isReallyPressed,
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

    var held: SpeakingKeys? { state.withLock { $0.held } }

    func choose(_ choices: [SpeakingKeys]) {
        state.withLock {
            $0.choices = choices
            $0.held = nil
        }
    }

    var isPaused: Bool {
        get { state.withLock { $0.isPaused } }
        set {
            state.withLock {
                $0.isPaused = newValue
                $0.pressed = []
            }
            if newValue { release() }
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
            defer {
                state.held = nil
                state.pressed = []
            }
            return state.isDown
        }
        if wasDown { tell(.holdUp) }
    }

    private func addTap() -> Bool {
        let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(0) { $0 | 1 << $1.rawValue }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context, event.getIntegerValueField(.eventSourceUserData) != KeyMonitor.ownEvent else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<KeyMonitor>.fromOpaque(context).takeUnretainedValue()
            let swallow = monitor.receive(
                type, code: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags,
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            )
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

    func receive(_ type: CGEventType, code: Int64, flags: CGEventFlags, isRepeat: Bool = false) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = state.withLockUnchecked({ $0.tap }) { CGEvent.tapEnable(tap: tap, enable: true) }
            checkHeldKey()
            return false
        }
        let (keys, isTaken) = state.withLock { state -> ([Key], Bool) in
            guard !state.isPaused else { return ([], false) }
            return switch type {
            case .keyDown: Self.press(&state, code: code, flags: flags, isRepeat: isRepeat)
            case .keyUp: Self.release(&state, code: code)
            case .flagsChanged: (Self.change(&state, flags: flags), false)
            case .leftMouseDown, .rightMouseDown: (state.isDown ? [.click] : [], false)
            default: ([], false)
            }
        }
        keys.forEach(tell)
        return isTaken
    }

    private static func press(_ state: inout State, code: Int64, flags: CGEventFlags, isRepeat: Bool) -> ([Key], Bool) {
        if code == state.taken { return ([], true) }
        if code == 53 { return state.isDown || state.takesEscape ? ([.escape], true) : ([], false) }
        state.pressed = state.pressed.filter { flags.contains($0.family.flag) }
        if !isRepeat, let choice = state.choices.first(where: { $0.matches(state.pressed, key: code) }) {
            let wasDown = state.isDown
            state.held = choice
            state.taken = code
            return ((wasDown ? [.other] : []) + [.holdDown(choice)], true)
        }
        state.isTyping = !state.pressed.isEmpty
        return (state.isDown ? [.other] : [], false)
    }

    private static func release(_ state: inout State, code: Int64) -> ([Key], Bool) {
        guard code == state.taken else { return ([], false) }
        state.taken = nil
        guard state.held?.key == code else { return ([], true) }
        state.held = nil
        return ([.holdUp], true)
    }

    private static func change(_ state: inout State, flags: CGEventFlags) -> [Key] {
        let pressed = ModifierKey.pressed(in: flags.rawValue)
        let hasNew = !pressed.isSubset(of: state.pressed)
        state.pressed = pressed
        if pressed.isEmpty { state.isTyping = false }
        if let held = state.held, !held.isCovered(by: pressed) {
            state.held = nil
            return [.holdUp]
        }
        guard hasNew else { return [] }
        let wasDown = state.isDown
        guard !state.isTyping, let choice = state.choices.first(where: { $0.matches(pressed) }) else { return wasDown ? [.other] : [] }
        state.held = choice
        return (wasDown ? [.other] : []) + [.holdDown(choice)]
    }

    private func tell(_ key: Key) {
        send(key, ProcessInfo.processInfo.systemUptime)
    }

    static func isReallyPressed(_ keys: SpeakingKeys) -> Bool {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        return keys.modifiers.allSatisfy { isDown($0.keyCode) || flags.contains($0.family.flag) } && (keys.key.map(isDown) ?? true)
    }

    private static func isDown(_ code: Int64) -> Bool {
        CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(code))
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
