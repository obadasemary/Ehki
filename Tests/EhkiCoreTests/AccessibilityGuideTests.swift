import EhkiCore
import Foundation
import Testing

private final class Waiter {
    private var guide = AccessibilityGuide()
    var state: AccessibilityGuide.State { guide.state }
    func wait(at time: TimeInterval) { guide.wait(at: time) }
    func stopWaiting() { guide.stopWaiting() }
    func show(_ help: AccessibilityGuide.Help) { guide.show(help) }
    func check(canType: Bool, areKeysRunning: Bool, at time: TimeInterval) -> Bool {
        guide.check(canType: canType, areKeysRunning: areKeysRunning, at: time)
    }
}

struct AccessibilityGuideTests {
    private func asked() -> Waiter {
        let guide = Waiter()
        _ = guide.check(canType: false, areKeysRunning: false, at: 0)
        guide.wait(at: 10)
        return guide
    }

    @Test func itWaitsOnlyAfterAsking() {
        let guide = Waiter()
        #expect(!guide.check(canType: false, areKeysRunning: false, at: 0))
        #expect(!guide.check(canType: false, areKeysRunning: false, at: 100))
        #expect(guide.state == .notAllowed)
        guide.wait(at: 100)
        #expect(guide.state == .waiting(nil))
    }

    @Test func itNoticesTheSwitchOnce() {
        let guide = asked()
        #expect(guide.check(canType: true, areKeysRunning: true, at: 12))
        #expect(guide.state == .allowed)
        #expect(!guide.check(canType: true, areKeysRunning: true, at: 13))
    }

    @Test func aPermissionFromBeforeIsNotNews() {
        let guide = Waiter()
        #expect(!guide.check(canType: true, areKeysRunning: true, at: 0))
        #expect(guide.state == .allowed)
        guide.wait(at: 1)
        #expect(guide.state == .allowed)
    }

    @Test func itOffersHelpByItselfAfterAWhile() {
        let guide = asked()
        _ = guide.check(canType: false, areKeysRunning: false, at: 39.9)
        #expect(guide.state == .waiting(nil))
        _ = guide.check(canType: false, areKeysRunning: false, at: 40)
        #expect(guide.state == .waiting(.alreadyOn))
        guide.show(.notInList)
        _ = guide.check(canType: false, areKeysRunning: false, at: 90)
        #expect(guide.state == .waiting(.notInList))
    }

    @Test func askingAgainStartsTheWaitAgain() {
        let guide = asked()
        guide.stopWaiting()
        #expect(guide.state == .notAllowed)
        guide.show(.alreadyOn)
        #expect(guide.state == .notAllowed)
        guide.wait(at: 50)
        _ = guide.check(canType: false, areKeysRunning: false, at: 60)
        #expect(guide.state == .waiting(nil))
    }

    @Test func itSaysWhenTheKeysDoNotStart() {
        let guide = asked()
        #expect(guide.check(canType: true, areKeysRunning: false, at: 11))
        #expect(guide.state == .starting)
        _ = guide.check(canType: true, areKeysRunning: false, at: 12)
        #expect(guide.state == .starting)
        _ = guide.check(canType: true, areKeysRunning: false, at: 13)
        #expect(guide.state == .keysFailed)
        #expect(!guide.check(canType: true, areKeysRunning: true, at: 14))
        #expect(guide.state == .allowed)
        _ = guide.check(canType: true, areKeysRunning: false, at: 15)
        #expect(guide.state == .starting)
    }

    @Test func turningItOffLaterStartsFromTheBeginning() {
        let guide = asked()
        _ = guide.check(canType: true, areKeysRunning: true, at: 11)
        _ = guide.check(canType: false, areKeysRunning: false, at: 12)
        #expect(guide.state == .notAllowed)
        #expect(guide.check(canType: true, areKeysRunning: true, at: 13))
    }
}
