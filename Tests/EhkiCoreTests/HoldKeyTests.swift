import EhkiCore
import Testing

struct HoldKeyTests {
    private func run(_ events: [(HoldKey.Event, Double)]) -> [HoldKey.Action?] {
        var key = HoldKey()
        return events.map { key.handle($0.0, at: $0.1) }
    }

    @Test func holdingRecordsUntilRelease() {
        #expect(run([(.down, 0), (.up, 2)]) == [.begin, .finish])
    }

    @Test func aQuickPressDoesNothing() {
        #expect(run([(.down, 0), (.up, 0.1)]) == [.begin, .tap])
    }

    @Test func doubleTapKeepsListeningUntilNextPress() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 0.4), (.down, 9), (.up, 9.1)])
            == [.begin, .tap, .begin, .lock, .finish, nil])
    }

    @Test func anExtraTapDoesNotStopWhatTheDoubleTapStarted() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.2), (.up, 0.3), (.down, 0.39), (.up, 0.5), (.down, 5)])
            == [.begin, .tap, .begin, .lock, nil, nil, .finish])
    }

    @Test func aDoubleTapStopsWithoutStartingAgain() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.2), (.up, 0.3), (.down, 6), (.up, 6.1), (.down, 6.23), (.up, 6.3), (.down, 7)])
            == [.begin, .tap, .begin, .lock, .finish, nil, nil, nil, .begin])
    }

    @Test func holdingAgainRightAfterAHoldStillListens() {
        #expect(run([(.down, 0), (.up, 2), (.down, 2.1)]) == [.begin, .finish, .begin])
    }

    @Test func slowSecondTapIsNotADoubleTap() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 1), (.up, 1.1)]) == [.begin, .tap, .begin, .tap])
    }

    @Test func holdingAfterATapIsANormalHold() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 3)]) == [.begin, .tap, .begin, .finish])
    }

    @Test func aSecondTapHeldALittleLongStillKeepsListening() {
        #expect(run([(.down, 0), (.up, 0.18), (.down, 0.19), (.up, 0.55), (.down, 9)]) == [.begin, .tap, .begin, .lock, .finish])
    }

    @Test func tapsHalfASecondApartAreADoubleTap() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.59), (.up, 0.7)]) == [.begin, .tap, .begin, .lock])
    }

    @Test func typingASpecialCharacterCancels() {
        #expect(run([(.down, 0), (.otherKey, 0.5), (.up, 1)]) == [.begin, .cancel, nil])
    }

    @Test func typingWhileHandsFreeKeepsListening() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.2), (.up, 0.3), (.otherKey, 1), (.escape, 2)])
            == [.begin, .tap, .begin, .lock, nil, .cancel])
    }

    @Test func onePressStartsAndOnePressStops() {
        var key = HoldKey(style: .press)
        let events: [(HoldKey.Event, Double)] = [(.down, 0), (.up, 0.1), (.otherKey, 1), (.down, 5), (.up, 5.1), (.down, 6)]
        #expect(events.map { key.handle($0.0, at: $0.1) } == [nil, .beginHandsFree, nil, .finish, nil, nil])
    }

    @Test(arguments: [HoldKey.Event.otherKey, .click, .escape])
    func aShortcutIsNotAPress(event: HoldKey.Event) {
        var key = HoldKey(style: .press)
        let events: [(HoldKey.Event, Double)] = [(.down, 0), (event, 0.1), (.up, 0.2), (.down, 1), (.up, 3)]
        #expect(events.allSatisfy { key.handle($0.0, at: $0.1) == nil })
    }

    @Test func startingFromTheMenuStopsWithTheKey() {
        var key = HoldKey()
        key.startHandsFree()
        #expect(key.handle(.down, at: 5) == .finish)
        #expect(key.handle(.up, at: 5.1) == nil)
        #expect(key.handle(.down, at: 6) == .begin)
    }
}
