import CoreGraphics
import EhkiCore
import Testing

struct PillSpotTests {
    private let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    private let size = CGSize(width: 400, height: 60)
    private func frame(_ spot: TypingSpot?) -> CGRect { PillSpot.frame(size: size, near: spot, in: area) }

    @Test func itSitsJustAboveTheCaretAndNeverOnIt() {
        let caret = CGRect(x: 800, y: 500, width: 1, height: 20)
        #expect(frame(TypingSpot(caret: caret, field: area)).minY == 528)
        let high = CGRect(x: 800, y: 975, width: 1, height: 20)
        #expect(frame(TypingSpot(caret: high)).maxY == 967)
    }

    @Test func itStaysOnTheScreen() {
        for x in [-50.0, 5, 1599, 1900] { #expect(area.contains(frame(TypingSpot(caret: CGRect(x: x, y: 5, width: 1, height: 20))))) }
    }

    @Test func aFieldAWindowAndNothingAtAll() {
        let field = CGRect(x: 600, y: 100, width: 600, height: 50)
        #expect(!frame(TypingSpot(field: field, window: area)).intersects(field))
        let window = CGRect(x: 200, y: 200, width: 800, height: 600)
        #expect(window.contains(frame(TypingSpot(window: window))))
        #expect(frame(nil).midX == 800)
    }

    @Test func accessibilityCountsFromTheTop() {
        #expect(PillSpot.flipped(CGRect(x: 1, y: 100, width: 5, height: 20), screenHeight: 1000) == CGRect(x: 1, y: 880, width: 5, height: 20))
    }

    @Test(arguments: [("AXList", false), ("AXOutline", false), ("AXTextArea", true), ("AXGroup", true)])
    func aFileListTakesNoText(role: String, takes: Bool) {
        let field = InsertionField(role: role, subrole: nil, attributes: [])
        #expect(field.takesText(in: .unrecognised) == takes)
        #expect(field.takesText(in: .browserBased))
    }
}
