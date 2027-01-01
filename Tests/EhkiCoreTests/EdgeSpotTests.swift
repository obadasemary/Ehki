import CoreGraphics
import EhkiCore
import Foundation
import Testing

struct EdgeSpotTests {
    private let area = CGRect(x: 0, y: 70, width: 1600, height: 900)
    private let second = CGRect(x: 1600, y: -200, width: 1000, height: 800)

    @Test func itTouchesTheEdgeItIsOn() {
        #expect(EdgeSpot(edge: .left).frame(thickness: 6, length: 46, in: area) == CGRect(x: 0, y: 497, width: 6, height: 46))
        #expect(EdgeSpot(edge: .right).frame(thickness: 6, length: 46, in: area) == CGRect(x: 1594, y: 497, width: 6, height: 46))
        #expect(EdgeSpot(edge: .bottom).frame(thickness: 6, length: 46, in: area) == CGRect(x: 777, y: 70, width: 46, height: 6))
    }

    @Test(arguments: ScreenEdge.allCases, [-3, 0, 0.2, 0.5, 1, 7, .nan])
    func itStaysInsideAndGrowsAroundItself(edge: ScreenEdge, share: Double) {
        let spot = EdgeSpot(edge: edge, share: share)
        let small = spot.frame(thickness: 6, length: 46, in: area)
        let grown = spot.frame(thickness: 32, length: EdgeSpot.longest, in: area)
        #expect(area.contains(grown))
        #expect(grown.contains(small))
    }

    @Test(arguments: ScreenEdge.allCases, [0.0, 0.3, 1])
    func droppingItWhereItIsKeepsIt(edge: ScreenEdge, share: Double) {
        let spot = EdgeSpot(edge: edge, share: share, screen: "b")
        let frame = spot.frame(thickness: 6, length: 46, in: second)
        let again = EdgeSpot.nearest(to: CGPoint(x: frame.midX, y: frame.midY), in: second, screen: "b")
        #expect(again.edge == edge && again.screen == "b")
        #expect(abs(again.share - share) < 0.001)
    }

    @Test func aDragGoesToTheNearestEdge() {
        #expect(EdgeSpot.nearest(to: CGPoint(x: 200, y: 600), in: area, screen: nil).edge == .left)
        #expect(EdgeSpot.nearest(to: CGPoint(x: 1500, y: 600), in: area, screen: nil).edge == .right)
        #expect(EdgeSpot.nearest(to: CGPoint(x: 700, y: 100), in: area, screen: nil).edge == .bottom)
        #expect(EdgeSpot.nearest(to: CGPoint(x: 5, y: 2000), in: area, screen: nil).share == 0)
    }

    @Test(arguments: ScreenEdge.allCases, [0.0, 0.5, 1])
    func theLabelOpensInwardAndNeverCoversTheMark(edge: ScreenEdge, share: Double) {
        let mark = EdgeSpot(edge: edge, share: share).frame(thickness: 32, length: EdgeSpot.longest, in: area)
        let label = EdgeSpot.label(CGSize(width: 320, height: 32), beside: mark, edge: edge, in: area)
        #expect(area.contains(label))
        #expect(!label.intersects(mark))
    }

    @Test func thePillWithNoFieldStaysClearOfAMarkAtTheBottom() {
        let mark = EdgeSpot(edge: .bottom).frame(thickness: 32, length: EdgeSpot.longest, in: area)
        #expect(!PillSpot.frame(size: CGSize(width: 420, height: 64), near: nil, in: area).intersects(mark))
    }

    @Test func itIsRememberedAsItWas() throws {
        let spot = EdgeSpot(edge: .bottom, share: 0.25, screen: "b")
        #expect(try JSONDecoder().decode(EdgeSpot.self, from: JSONEncoder().encode(spot)) == spot)
    }

    private func screens(_ windows: [CGRect] = []) -> [EdgeScreen] {
        [
            EdgeScreen(id: "a", frame: CGRect(x: 0, y: 0, width: 1600, height: 1000), visible: area, notch: 32, windows: windows),
            EdgeScreen(id: "b", frame: second, visible: second, windows: windows),
        ]
    }

    @Test func anUnpluggedScreenFallsBackToTheMainOneUntilItReturns() {
        let spot = EdgeSpot(screen: "b")
        #expect(EdgeScreen.holding(spot, among: screens())?.id == "b")
        #expect(EdgeScreen.holding(spot, among: [screens()[0]])?.id == "a")
        #expect(EdgeScreen.holding(EdgeSpot(), among: screens())?.id == "a")
        #expect(EdgeScreen.holding(spot, among: []) == nil)
    }

    @Test func aDragFindsTheScreenUnderThePointer() {
        #expect(EdgeScreen.under(CGPoint(x: 1700, y: 0), among: screens())?.id == "b")
        #expect(EdgeScreen.under(CGPoint(x: 100, y: 1005), among: screens())?.id == "a")
    }

    @Test(arguments: [80.0, 0])
    func aLargeWindowBesideTheDockIsNotFullScreen(left: Double) {
        let visible = CGRect(x: left, y: 0, width: 1520, height: 968)
        let screen = EdgeScreen(id: "a", frame: CGRect(x: 0, y: 0, width: 1600, height: 1000), visible: visible, notch: 32, windows: [visible])
        #expect(screen.area == visible)
    }

    @Test func aFullScreenAppGivesTheSpaceOfTheDock() {
        let whole = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let free = CGRect(x: 0, y: 0, width: 1600, height: 970)
        #expect(screens()[0].area == area)
        #expect(screens([whole])[0].area == free)
        #expect(screens([CGRect(x: 0, y: 0, width: 800, height: 968), CGRect(x: 800, y: 0, width: 800, height: 968)])[0].area == free)
        #expect(screens([area])[0].area == area)
        #expect(screens([CGRect(x: 300, y: 0, width: 800, height: 600)])[0].area == area)
        #expect(screens([whole])[1].area == second)
    }
}
