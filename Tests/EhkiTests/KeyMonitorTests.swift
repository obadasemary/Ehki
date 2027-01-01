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
    private let right = SpeakingKeys([.rightOption])
    private let command = SpeakingKeys([.rightCommand])
    private let chord = SpeakingKeys([.leftControl, .leftOption], style: .press)
    private let down = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | ModifierKey.rightOption.flag)

    private func monitor() -> KeyMonitor {
        KeyMonitor(
            choices: [right], isPressed: { [keyboard] _ in keyboard.isPressed.withLock { $0 } },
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
        #expect(keyboard.heard == [.holdDown(right)])
        keyboard.isPressed.withLock { $0 = false }
        _ = monitor.receive(type, code: 0, flags: [])
        #expect(keyboard.heard == [.holdDown(right), .holdUp])
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        #expect(keyboard.heard == [.holdDown(right), .holdUp])
    }

    @Test func wakingReadsTheRealKey() {
        let monitor = holding()
        monitor.checkHeldKey()
        #expect(keyboard.heard == [.holdDown(right)])
        keyboard.isPressed.withLock { $0 = false }
        monitor.checkHeldKey()
        monitor.checkHeldKey()
        #expect(keyboard.heard == [.holdDown(right), .holdUp])
    }

    @Test func stoppingReleasesAHeldKey() {
        let monitor = holding()
        monitor.stop()
        monitor.stop()
        #expect(keyboard.heard == [.holdDown(right), .holdUp])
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
        #expect(keyboard.heard == [.holdDown(right), .other])
    }

    @Test func aNewKeyStartsReleased() {
        let monitor = holding()
        monitor.choose([command])
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        #expect(keyboard.heard == [.holdDown(right)])
        _ = monitor.receive(.flagsChanged, code: 54, flags: CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | ModifierKey.rightCommand.flag))
        #expect(keyboard.heard == [.holdDown(right), .holdDown(command)])
    }

    @Test func anyChosenKeyWorksAndTheOtherDoesNotEndIt() {
        let monitor = monitor()
        monitor.choose(SpeakingKeys.standard)
        let left = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | ModifierKey.leftOption.flag)
        _ = monitor.receive(.flagsChanged, code: 58, flags: left)
        #expect(monitor.held == SpeakingKeys([.leftOption]))
        _ = monitor.receive(.flagsChanged, code: 61, flags: left.union(down))
        _ = monitor.receive(.flagsChanged, code: 58, flags: down)
        _ = monitor.receive(.flagsChanged, code: 61, flags: [])
        _ = monitor.receive(.flagsChanged, code: 61, flags: down)
        #expect(keyboard.heard == [.holdDown(SpeakingKeys([.leftOption])), .other, .holdUp, .holdDown(right)])
    }

    private func flags(_ keys: ModifierKey...) -> CGEventFlags {
        CGEventFlags(rawValue: keys.reduce(0) { $0 | $1.flag | $1.family.flag.rawValue })
    }

    private func press(_ monitor: KeyMonitor, _ steps: [ModifierKey]...) {
        for step in steps {
            _ = monitor.receive(.flagsChanged, code: 0, flags: CGEventFlags(rawValue: step.reduce(0) { $0 | $1.flag | $1.family.flag.rawValue }))
        }
    }

    @Test(arguments: [[ModifierKey.leftControl, .leftOption], [.leftOption, .rightControl]])
    func twoKeysTogetherWorkInAnyOrderAndOnEitherSide(keys: [ModifierKey]) {
        let monitor = monitor()
        monitor.choose([chord])
        press(monitor, [keys[0]], keys, [keys[1]], [])
        #expect(keyboard.heard == [.holdDown(chord), .holdUp])
    }

    @Test func threeKeysTogetherWork() {
        let three = SpeakingKeys([.leftControl, .leftOption, .leftShift], style: .press)
        let monitor = monitor()
        monitor.choose([three])
        press(monitor, [.leftControl], [.leftControl, .leftOption], [.leftControl, .leftOption, .leftShift], [])
        #expect(keyboard.heard == [.holdDown(three), .holdUp])
    }

    @Test func addingAKeyMovesFromTheSmallerChoiceToTheLarger() {
        let left = SpeakingKeys([.leftOption])
        let monitor = monitor()
        monitor.choose([left, chord])
        press(monitor, [.leftOption], [.leftOption, .leftControl], [.leftOption], [])
        #expect(keyboard.heard == [.holdDown(left), .other, .holdDown(chord), .holdUp])
    }

    @Test func aShortcutThatPassesThroughIsNotAStart() {
        let monitor = monitor()
        monitor.choose([chord])
        press(monitor, [.leftControl])
        _ = monitor.receive(.keyDown, code: 123, flags: flags(.leftControl))
        press(monitor, [.leftControl, .leftOption], [])
        #expect(keyboard.heard.isEmpty)
    }

    @Test func aTypingKeyInAChoiceIsKeptFromTheApp() {
        let space = SpeakingKeys([.leftOption], key: 49)
        let monitor = monitor()
        monitor.choose([space])
        press(monitor, [.leftOption])
        #expect(monitor.receive(.keyDown, code: 49, flags: flags(.leftOption)))
        #expect(monitor.receive(.keyDown, code: 49, flags: flags(.leftOption), isRepeat: true))
        press(monitor, [])
        #expect(monitor.receive(.keyDown, code: 49, flags: [], isRepeat: true))
        #expect(monitor.receive(.keyUp, code: 49, flags: []))
        #expect(!monitor.receive(.keyDown, code: 49, flags: []))
        #expect(!monitor.receive(.keyUp, code: 49, flags: []))
        #expect(keyboard.heard == [.holdDown(space), .holdUp])
    }

    @Test func aFunctionKeyAloneWorks() {
        let key = SpeakingKeys([], key: 96)
        let monitor = monitor()
        monitor.choose([key])
        #expect(monitor.receive(.keyDown, code: 96, flags: .maskSecondaryFn))
        #expect(monitor.receive(.keyUp, code: 96, flags: .maskSecondaryFn))
        #expect(keyboard.heard == [.holdDown(key), .holdUp])
    }

    @Test func nothingStartsWhileKeysAreBeingChosen() {
        let monitor = monitor()
        monitor.isPaused = true
        press(monitor, [.rightOption], [])
        #expect(keyboard.heard.isEmpty)
        monitor.isPaused = false
        press(monitor, [.rightOption])
        #expect(keyboard.heard == [.holdDown(right)])
    }

    @Test func aClickIsPassedOnOnlyWhileAKeyIsDown() {
        let monitor = monitor()
        #expect(!monitor.receive(.leftMouseDown, code: 0, flags: []))
        press(monitor, [.rightOption])
        #expect(!monitor.receive(.leftMouseDown, code: 0, flags: down))
        #expect(keyboard.heard == [.holdDown(right), .click])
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
        #expect(keyboard.heard == [.holdDown(right), .escape])
    }
}
