import CoreGraphics
@testable import Ehki
import Foundation
import Synchronization
import Testing

struct KeyMonitorTests {
    private final class Keyboard: Sendable {
        let isPressed = Mutex(true)
        let keys = Mutex<[KeyMonitor.Key]>([])
        var heard: [KeyMonitor.Key] { keys.withLock { $0 } }
    }

    private let keyboard = Keyboard()
    private let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | HoldKeyChoice.rightOption.flag)

    private func monitor() -> KeyMonitor {
        KeyMonitor(
            choices: [.rightOption], isPressed: { [keyboard] _ in keyboard.isPressed.withLock { $0 } },
            send: { [keyboard] key, _ in keyboard.keys.withLock { $0.append(key) } }
        )
    }

    private func holding() -> KeyMonitor {
        let monitor = monitor()
        #expect(!monitor.receive(.flagsChanged, code: 61, flags: down))
        return monitor
    }

    @Test(arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput])
    func aReleaseMissedWhileTheTapWasOffIsMadeUp(type: CGEventType) {
        let monitor = holding()
        _ = monitor.receive(type, code: 0, flags: [])
        #expect(keyboard.heard == [.holdDown])
        keyboard.isPressed.withLock { $0 = false }
        _ = monitor.receive(type, code: 0, flags: [])
        #expect(keyboard.heard == [.holdDown, .holdUp])
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        #expect(keyboard.heard == [.holdDown, .holdUp])
    }

    @Test func wakingReadsTheRealKey() {
        let monitor = holding()
        monitor.checkHeldKey()
        #expect(keyboard.heard == [.holdDown])
        keyboard.isPressed.withLock { $0 = false }
        monitor.checkHeldKey()
        monitor.checkHeldKey()
        #expect(keyboard.heard == [.holdDown, .holdUp])
    }

    @Test func stoppingReleasesAHeldKey() {
        let monitor = holding()
        monitor.stop()
        monitor.stop()
        #expect(keyboard.heard == [.holdDown, .holdUp])
    }

    @Test func escIsTakenOnlyWhileItMeansSomething() {
        let idle = monitor()
        #expect(!idle.receive(.keyDown, code: 53, flags: []))
        #expect(keyboard.heard.isEmpty)
        idle.takesEscape = true
        #expect(idle.receive(.keyDown, code: 53, flags: []))
        #expect(keyboard.heard == [.escape])
        #expect(holding().receive(.keyDown, code: 53, flags: []))
    }

    @Test func ordinaryTypingIsNotPassedOn() {
        let monitor = monitor()
        monitor.takesEscape = true
        #expect(!monitor.receive(.keyDown, code: 0, flags: []))
        #expect(keyboard.heard.isEmpty)
        _ = monitor.receive(.flagsChanged, code: 61, flags: down)
        #expect(!monitor.receive(.keyDown, code: 0, flags: down))
        #expect(keyboard.heard == [.holdDown, .other])
    }

    @Test func aNewKeyStartsReleased() {
        let monitor = holding()
        monitor.choose([.rightCommand])
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        #expect(keyboard.heard == [.holdDown])
        _ = monitor.receive(.flagsChanged, code: 54, flags: CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | HoldKeyChoice.rightCommand.flag))
        #expect(keyboard.heard == [.holdDown, .holdDown])
    }

    @Test func anyChosenKeyWorksAndTheOtherDoesNotEndIt() {
        let monitor = monitor()
        monitor.choose([.rightOption, .leftOption])
        let left = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | HoldKeyChoice.leftOption.flag)
        _ = monitor.receive(.flagsChanged, code: 58, flags: left)
        #expect(monitor.held == .leftOption)
        _ = monitor.receive(.flagsChanged, code: 61, flags: left.union(down))
        _ = monitor.receive(.flagsChanged, code: 58, flags: down)
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        _ = monitor.receive(.flagsChanged, code: 61, flags: down)
        #expect(keyboard.heard == [.holdDown, .other, .holdUp, .holdDown])
    }

    @Test func aTapThreadEndsWithItsTap() {
        var context = CFRunLoopSourceContext()
        let source = CFRunLoopSourceCreate(nil, 0, &context)!
        let ended = DispatchSemaphore(value: 0)
        let thread = TapThread(source: source) { ended.signal() }
        #expect(ended.wait(timeout: .now() + 0.1) == .timedOut)
        thread.stop()
        #expect(ended.wait(timeout: .now() + 10) == .success)
        let early = TapThread(source: CFRunLoopSourceCreate(nil, 0, &context)!) { ended.signal() }
        early.stop()
        #expect(ended.wait(timeout: .now() + 10) == .success)
    }

    @Test @MainActor func keysAreAnsweredWhileTheMainThreadIsBusy() {
        let monitor = monitor()
        let answered = DispatchSemaphore(value: 0)
        let down = down
        DispatchQueue.global().async {
            _ = monitor.receive(.flagsChanged, code: 61, flags: down)
            _ = monitor.receive(.keyDown, code: 53, flags: down)
            answered.signal()
        }
        #expect(answered.wait(timeout: .now() + 10) == .success)
        #expect(keyboard.heard == [.holdDown, .escape])
    }
}
