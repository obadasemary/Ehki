import AppKit

@MainActor
final class KeyMonitor {
    enum Key {
        case holdDown
        case holdUp
        case escape
        case other
    }

    var choice: HoldKeyChoice
    private let handle: (Key) -> Bool
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isDown = false

    init(choice: HoldKeyChoice, handle: @escaping (Key) -> Bool) {
        self.choice = choice
        self.handle = handle
    }

    var isRunning: Bool { tap.map(CGEvent.tapIsEnabled) ?? false }

    func start() {
        guard tap == nil else { return }
        let mask = 1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<KeyMonitor>.fromOpaque(context).takeUnretainedValue()
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            let swallow = MainActor.assumeIsolated { monitor.receive(type, code: code, flags: flags) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: CGEventMask(mask),
            callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        source = nil
        tap = nil
        isDown = false
    }

    private func receive(_ type: CGEventType, code: Int64, flags: CGEventFlags) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .keyDown:
            return handle(code == 53 ? .escape : .other)
        case .flagsChanged where code == choice.keyCode:
            let pressed = flags.rawValue & choice.flag != 0
            guard pressed != isDown else { return false }
            if pressed {
                let others: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand, .maskSecondaryFn]
                guard flags.intersection(others.subtracting(choice.family)).isEmpty else { return false }
            }
            isDown = pressed
            _ = handle(pressed ? .holdDown : .holdUp)
            return false
        case .flagsChanged:
            return isDown ? handle(.other) : false
        default:
            return false
        }
    }
}
