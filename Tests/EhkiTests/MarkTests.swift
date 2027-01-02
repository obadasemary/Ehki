@testable import Ehki
import AppKit
import CoreGraphics
import EhkiCore
import Foundation
import Testing

@MainActor
struct MarkTests {
    private static func drawing(_ name: String) throws -> String {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "docs/mockups/2027-01-02-redesign/nabra/icon")
        return try String(contentsOf: folder.appending(path: name), encoding: .utf8)
    }

    private static func points(_ path: String) -> [CGPoint] {
        path.split(whereSeparator: { "MLZ".contains($0) }).map { pair in
            let numbers = pair.split(separator: " ").map { Double($0)! }
            return CGPoint(x: numbers[0], y: numbers[1])
        }
    }

    private static func corners(_ path: CGPath) -> [CGPoint] {
        var points: [CGPoint] = []
        path.applyWithBlock { element in
            if element.pointee.type != .closeSubpath { points.append(element.pointee.points[0]) }
        }
        return points
    }

    private static func distance(_ one: [CGPoint], _ other: [CGPoint]) -> Double {
        zip(one, other).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? .infinity
    }

    @Test func theFilledShapeIsTheOneInTheDesign() throws {
        let text = try Self.drawing("menubar-recording.svg")
        let path = try #require(text.components(separatedBy: " d=\"").last?.components(separatedBy: "\"").first)
        let wanted = Self.points(path)
        #expect(wanted.count == 180)
        #expect(Self.distance(Self.corners(MarkShape.silhouette(grow: 2)), wanted) < 0.01)
    }

    @Test func theOpenShapeIsTheOneInTheDesign() throws {
        let text = try Self.drawing("menubar-idle.svg")
        let path = try #require(text.components(separatedBy: " d=\"").dropFirst().first?.components(separatedBy: "\"").first)
        let wanted = Self.points(path)
        #expect(wanted.count == 360)
        #expect(Self.distance(Self.corners(MarkShape.solid(hole: (32, 22, 21))), wanted) < 0.01)
    }

    @Test func theLinesAreTheOnesInTheDesign() throws {
        let lines = try Self.drawing("ehki-1024.svg").matches(of: /<ellipse rx="([\d.]+)" ry="([\d.]+)" transform="rotate\((-?[\d.]+)\)"/)
        #expect(lines.count == 29)
        for (index, line) in lines.enumerated() {
            let loop = MarkShape.loop(Double(index) / 28)
            #expect(abs(loop.rx - Double(line.1)!) < 0.01)
            #expect(abs(loop.ry - Double(line.2)!) < 0.01)
            #expect(abs(loop.degrees - Double(line.3)!) < 0.01)
        }
    }

    @Test func colorsMixAsInTheDesign() {
        #expect(MarkInk.mix(0x000000, 0xFFFFFF, 0.5) == 0x808080)
        #expect(MarkInk.mix(0x3FE3FF, 0x86AEFF, 0.45) == 0x5FCBFF)
    }

    @Test func theMenuBarShowsWhatEhkiIsDoing() {
        #expect(MenuBarMark.State(.idle) == .waiting)
        #expect(MenuBarMark.State(.starting) == .waiting)
        #expect(MenuBarMark.State(.listening) == .recording)
        #expect(MenuBarMark.State(.working) == .thinking)
        #expect(MenuBarMark.State(.finished(.cancelled)) == .waiting)
        #expect(MenuBarMark.picture(.recording).isTemplate)
        #expect(MenuBarMark.picture(.waiting) !== MenuBarMark.picture(.recording))
    }
}
