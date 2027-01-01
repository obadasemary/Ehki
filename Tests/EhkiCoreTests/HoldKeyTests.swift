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
        #expect(run([(.down, 0), (.up, 0.1)]) == [.begin, .cancel])
    }

    @Test func doubleTapKeepsListeningUntilNextPress() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 0.4), (.down, 9), (.up, 9.1)])
            == [.begin, .cancel, .begin, .lock, .finish, nil])
    }

    @Test func slowSecondTapIsNotADoubleTap() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 1), (.up, 1.1)]) == [.begin, .cancel, .begin, .cancel])
    }

    @Test func holdingAfterATapIsANormalHold() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.3), (.up, 3)]) == [.begin, .cancel, .begin, .finish])
    }

    @Test func typingASpecialCharacterCancels() {
        #expect(run([(.down, 0), (.otherKey, 0.5), (.up, 1)]) == [.begin, .cancel, nil])
    }

    @Test func typingWhileHandsFreeKeepsListening() {
        #expect(run([(.down, 0), (.up, 0.1), (.down, 0.2), (.up, 0.3), (.otherKey, 1), (.escape, 2)])
            == [.begin, .cancel, .begin, .lock, nil, .cancel])
    }

    @Test func theLimitKeepsWhatWasSaid() {
        #expect(run([(.down, 0), (.limitReached, 300), (.up, 301)]) == [.begin, .finish, nil])
    }

    @Test func startingFromTheMenuStopsWithTheKey() {
        var key = HoldKey()
        key.startHandsFree()
        #expect(key.handle(.down, at: 5) == .finish)
        #expect(key.handle(.up, at: 5.1) == nil)
        #expect(key.handle(.down, at: 6) == .begin)
    }
}
