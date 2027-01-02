import CoreGraphics
import Foundation

enum MarkShape {
    struct Loop {
        let rx, ry, degrees: Double
    }

    typealias Bar = (x: Double, half: Double)
    typealias Hole = (rx: Double, ry: Double, degrees: Double)

    static let fiveBars: [Bar] = [(-12, 2.5), (-6, 6.5), (0, 11.5), (6, 5), (12, 2.5)]
    static let threeBars: [Bar] = [(-9, 4.5), (0, 10), (9, 4.5)]
    static let hole: Hole = (30.5, 17.5, 21)

    private static let steps = 180
    private static let edges: (outer: [Double], inner: [Double]) = {
        let angles = (0..<steps).map { Double($0) / Double(steps) * 2 * .pi }
        return (angles.map { edge(at: $0, outer: true) }, angles.map { edge(at: $0, outer: false) })
    }()
    private static let softEdge: [Double] = (0..<steps).map { step in
        let angle = Double(step) / Double(steps) * 2 * .pi
        var sum = 0.0
        for near in -4...4 { sum += edge(at: angle + Double(near) * 0.032, outer: true) * Double(5 - abs(near)) }
        return sum / 25
    }

    static func loop(_ part: Double, swell: Double = 1) -> Loop {
        Loop(rx: 35 + 10 * swell * cos(part * 2 * .pi), ry: 25 + 12 * swell * sin(part * 2 * .pi), degrees: -68 + 115 * part)
    }

    static func silhouettePoints(push: Double = 1, grow: Double = 0) -> [CGPoint] {
        points(softEdge.map { 41.5 + ($0 - 41.5) * push + grow })
    }

    static func silhouette(push: Double = 1, grow: Double = 0) -> CGPath { closed(silhouettePoints(push: push, grow: grow)) }

    static func almond(_ hole: Hole) -> CGPath {
        closed(points((0..<steps).map { step in
            let angle = Double(step) / Double(steps) * 2 * .pi - hole.degrees * .pi / 180
            return pow(pow(abs(cos(angle)) / hole.rx, 1.72) + pow(abs(sin(angle)) / hole.ry, 1.72), -1 / 1.72)
        }))
    }

    static func solid(hole: Hole? = hole, grow: Double = 0) -> CGPath {
        let path = CGMutablePath()
        path.addPath(silhouette(grow: grow))
        if let hole { path.addPath(almond(hole)) }
        return path
    }

    static func band() -> CGPath {
        let path = CGMutablePath()
        path.addPath(closed(points(edges.outer)))
        path.addPath(closed(points(edges.inner)))
        return path
    }

    static func bars(_ bars: [Bar]) -> CGPath {
        let path = CGMutablePath()
        for bar in bars {
            path.move(to: CGPoint(x: bar.x, y: -bar.half))
            path.addLine(to: CGPoint(x: bar.x, y: bar.half))
        }
        return path
    }

    private static func edge(at angle: Double, outer: Bool) -> Double {
        let reaches = (0...90).map { index in
            let loop = loop(Double(index) / 90)
            let turned = angle - loop.degrees * .pi / 180
            return 1 / hypot(cos(turned) / loop.rx, sin(turned) / loop.ry)
        }
        return outer ? reaches.max()! : reaches.min()!
    }

    private static func points(_ radii: [Double]) -> [CGPoint] {
        radii.enumerated().map { step, radius in
            let angle = Double(step) / Double(steps) * 2 * .pi
            return CGPoint(x: radius * cos(angle), y: radius * sin(angle))
        }
    }

    private static func closed(_ points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        return path
    }
}

struct MarkInk: Equatable {
    let english, blend, arabic, voice: Int
    var isSharp = false

    static let night = MarkInk(english: 0x3FE3FF, blend: 0x86AEFF, arabic: 0xB77BFF, voice: 0xF0FBFF)

    var sharp: MarkInk {
        var ink = self
        ink.isSharp = true
        return ink
    }

    static func color(_ hex: Int, alpha: Double = 1) -> CGColor {
        CGColor(
            srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: alpha
        )
    }

    static func mix(_ one: Int, _ other: Int, _ part: Double) -> Int {
        var mixed = 0
        for shift in [16, 8, 0] {
            let (from, to) = (Double(one >> shift & 0xFF), Double(other >> shift & 0xFF))
            mixed |= Int((from * (1 - part) + to * part).rounded()) << shift
        }
        return mixed
    }

    func fill(_ context: CGContext) {
        let stops: [(Double, Int)] = isSharp
            ? [(0, english), (0.36, Self.mix(english, blend, 0.45)), (0.64, Self.mix(arabic, blend, 0.45)), (1, arabic)]
            : [(0, english), (0.5, blend), (1, arabic)]
        let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { Self.color($0.1) } as CFArray, locations: stops.map { CGFloat($0.0) }
        )!
        context.drawLinearGradient(
            gradient, start: CGPoint(x: -44, y: 12), end: CGPoint(x: 44, y: -12), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
}

extension CGContext {
    func markBars(_ bars: [MarkShape.Bar], width: Double, color: CGColor) {
        setStrokeColor(color)
        setLineWidth(width)
        setLineCap(.round)
        addPath(MarkShape.bars(bars))
        strokePath()
    }

    func markSolid(_ ink: MarkInk, hole: MarkShape.Hole? = MarkShape.hole, grow: Double = 0) {
        saveGState()
        addPath(MarkShape.solid(hole: hole, grow: grow))
        clip(using: .evenOdd)
        ink.fill(self)
        restoreGState()
    }

    func markLines(_ ink: MarkInk, count: Int = 29, width: Double = 1.28, alpha: Double = 0.9, body: Double = 0, swell: Double = 1) {
        if body > 0 {
            saveGState()
            setAlpha(body)
            beginTransparencyLayer(auxiliaryInfo: nil)
            addPath(MarkShape.band())
            clip(using: .evenOdd)
            ink.fill(self)
            endTransparencyLayer()
            restoreGState()
        }
        saveGState()
        setAlpha(alpha)
        beginTransparencyLayer(auxiliaryInfo: nil)
        setLineWidth(width)
        for index in 0..<count {
            let loop = MarkShape.loop(Double(index) / Double(count - 1), swell: swell)
            saveGState()
            rotate(by: loop.degrees * .pi / 180)
            addEllipse(in: CGRect(x: -loop.rx, y: -loop.ry, width: 2 * loop.rx, height: 2 * loop.ry))
            replacePathWithStrokedPath()
            clip()
            ink.fill(self)
            restoreGState()
        }
        endTransparencyLayer()
        restoreGState()
    }
}

extension CGContext {
    func markBang(_ color: CGColor, width: Double, scale: Double = 1) {
        setStrokeColor(color)
        setLineWidth(width * scale)
        setLineCap(.round)
        for (from, to) in [(-10.0, 2.0), (10, 10.2)] {
            move(to: CGPoint(x: 0, y: from * scale))
            addLine(to: CGPoint(x: 0, y: to * scale))
        }
        strokePath()
    }
}
