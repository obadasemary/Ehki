import CoreText
import SwiftUI

struct IntroWord {
    let path: Path
    let width: Double
    let isLatin: Bool
    let x: Double

    static func outline(_ text: String, font: CTFont, isRightToLeft: Bool) -> (path: Path, width: Double) {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = isRightToLeft ? .rightToLeft : .leftToRight
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: style]))
        let outlines = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let value = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as CFTypeRef
            guard CFGetTypeID(value) == CTFontGetTypeID() else { continue }
            let runFont = unsafeDowncast(value, to: CTFont.self)
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &places)
            for index in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(runFont, glyphs[index], nil) else { continue }
                outlines.addPath(glyph, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: places[index].x, ty: -places[index].y))
            }
        }
        return (Path(outlines), CTLineGetTypographicBounds(line, nil, nil, nil))
    }
}

struct IntroSentence {
    private static let rows = 13

    let words: [IntroWord]
    let size: Double
    let width: Double
    let isRightToLeft: Bool

    init(_ text: String, size wanted: Double, fitting space: Double = .infinity) {
        isRightToLeft = text.unicodeScalars.contains { $0.properties.numericType == nil && (0x600...0x6FF).contains($0.value) }
        let isRightToLeft = isRightToLeft
        let parts = text.split(separator: " ").map { $0.trimmingCharacters(in: ["."]) }
        func measured(_ size: Double) -> [(path: Path, width: Double)] {
            let font = NSFont.systemFont(ofSize: size, weight: .bold) as CTFont
            return parts.map { IntroWord.outline($0, font: font, isRightToLeft: isRightToLeft) }
        }
        func long(_ size: Double) -> Double { measured(size).reduce(-size * 0.25) { $0 + $1.width + size * 0.25 } }
        size = min(wanted, wanted * space / long(wanted))
        let gap = size * 0.25
        var x = 0.0
        var placed: [IntroWord] = []
        for (part, shape) in zip(parts, measured(size)) {
            let isLatin = part.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic }
            placed.append(IntroWord(path: shape.path, width: shape.width, isLatin: isLatin, x: isRightToLeft ? -x - shape.width : x))
            x += shape.width + gap
        }
        words = placed
        width = x - gap
    }

    private var way: Double { isRightToLeft ? -1 : 1 }

    func end(from start: CGPoint) -> CGPoint { start.moved(way * (width + size * 0.2), -size * 0.07) }

    func caret(at start: CGPoint) -> CGRect {
        CGRect(x: start.x - size * 0.03, y: start.y - size * 0.84, width: size * 0.06, height: size * 1.08)
    }

    func draw(_ index: Int, at start: CGPoint, opacity: Double = 1, color: Int, in context: GraphicsContext) {
        guard opacity > 0 else { return }
        var context = context
        context.opacity *= opacity
        context.translateBy(x: start.x + words[index].x, y: start.y)
        context.fill(words[index].path, with: .color(Color(hex: color)))
    }

    func underline(_ index: Int, at start: CGPoint, shown: Double, colors: ThemeColors, in context: GraphicsContext) {
        guard shown > 0 else { return }
        let word = words[index]
        let left = start.moved(word.x, size * 0.36)
        context.stroke(
            Path { $0.move(to: left); $0.addLine(to: left.moved(word.width * shown, 0)) },
            with: .color(Color(hex: word.isLatin ? colors.english : colors.arabic)), style: .round(size * 0.06)
        )
    }

    func weave(
        _ index: Int, at start: CGPoint, time: Double, from begin: Double, to end: Double, colors: ThemeColors, in context: GraphicsContext,
        rim: (Double) -> CGPoint
    ) {
        let reaching = 0.42
        func part(_ from: Double, _ to: Double) -> Double { ((time - from) / (to - from)).kept(0, 1) }
        let reach = part(begin, begin + reaching).eased
        guard reach > 0 else { return }
        if time >= end + 0.12 { return draw(index, at: start, color: colors.ink, in: context) }
        let settle = part(begin + reaching - 0.04, end - 0.1).eased
        let leave = part(end - 0.35, end).eased
        let word = words[index]
        let unit = size / 100
        let (left, right) = (start.x + word.x, start.x + word.x + word.width)
        let (near, far) = isRightToLeft ? (right + 10 * unit, left - 14 * unit) : (left - 10 * unit, right + 14 * unit)
        func row(_ row: Double, _ x: Double) -> Double {
            start.y + unit * (-84 + row * 124 / Double(Self.rows - 1) + sin(x / unit * 0.03 + row * 0.5 - time * 2.4) * 7 * (1 - settle * 0.75))
        }
        func across(_ line: Double, from: Double, to: Double, steps: Int) -> [CGPoint] {
            (0...steps).map { step in
                let x = from.mixed(with: to, Double(step) / Double(steps))
                return CGPoint(x: x, y: row(line, x))
            }
        }
        let hues = word.isLatin ? [colors.english, colors.english, colors.blend] : [colors.blend, colors.arabic, colors.arabic]
        let ink = GraphicsContext.Shading.linearGradient(
            Gradient(colors: hues.map { Color(hex: $0) }), startPoint: CGPoint(x: left, y: start.y), endPoint: CGPoint(x: right, y: start.y)
        )
        if settle < 1 {
            var threads = Path()
            for line in 0..<Self.rows {
                let share = Double(line) / Double(Self.rows - 1)
                let root = rim(isRightToLeft ? share : 1 - share)
                let entry = CGPoint(x: near, y: row(Double(line), near))
                let out = near - way * (18 + share * 58) * unit
                let top = row(0, near) - (34 + share * 16) * unit
                let lead = [
                    root, CGPoint(x: root.x.mixed(with: out, 0.42), y: root.y.mixed(with: top, 0.5)),
                    CGPoint(x: root.x.mixed(with: out, 0.86), y: root.y.mixed(with: top, 0.93)), CGPoint(x: out, y: top.mixed(with: entry.y, 0.55)),
                    CGPoint(x: out.mixed(with: near, 0.42), y: entry.y - (3 + 5 * share) * unit), entry,
                ]
                let whole = (0...12).map { lead.smooth(Double($0) / 12) } + across(Double(line), from: near, to: far, steps: 20).dropFirst()
                let uneven = 1 - 0.12 * Double(line * 5 % 7) / 6
                let (tail, head) = (leave * 12 / 32, reach >= 1 ? 1 : reach * uneven)
                threads.addSmooth((0...26).map { whole.smooth(tail.mixed(with: max(tail, head), Double($0) / 26)) })
            }
            var loose = context
            loose.opacity *= 1 - settle
            loose.stroke(threads, with: ink, style: .round(1.9 * max(unit, 0.6)))
        }
        if settle > 0 {
            var inside = context
            inside.translateBy(x: start.x + word.x, y: start.y)
            inside.clip(to: word.path)
            inside.translateBy(x: -start.x - word.x, y: -start.y)
            inside.opacity *= settle
            let box = Path(CGRect(x: left - 8, y: start.y - size * 1.2, width: word.width + 16, height: size * 1.8))
            var wash = inside
            wash.opacity *= 0.25 + 0.45 * settle
            wash.fill(box, with: ink)
            var hatch = Path()
            for line in 0..<(Self.rows * 2 - 1) { hatch.addSmooth(across(Double(line) / 2, from: near, to: far, steps: 14)) }
            inside.stroke(hatch, with: ink, style: .round(3.6 * unit))
        }
        draw(index, at: start, opacity: part(end - 0.28, end + 0.12).eased, color: colors.ink, in: context)
    }
}
