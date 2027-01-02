import CoreText
import SwiftUI

typealias Ink = KeyPath<ThemeColors, Int>

func ramp(_ t: Double, _ start: Double, _ length: Double) -> Double { ((t - start) / length).kept(0, 1) }
func pop(_ part: Double) -> Double { part >= 1 ? 1 : 1 + 2.7 * pow(part - 1, 3) + 1.7 * pow(part - 1, 2) }
func hash(_ seed: Int) -> Double { abs(sin(Double(seed) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1) }

@MainActor
enum Face {
    private static var folder = ""

    static func register(_ path: String) {
        folder = path
        for name in ["Bold", "SemiBold"] {
            guard CTFontManagerRegisterFontsForURL(URL(filePath: "\(path)/IBMPlexSansArabic-\(name).ttf") as CFURL, .process, nil) else { fatalError(name) }
        }
    }

    static func font(_ size: Double, _ weight: NSFont.Weight = .bold) -> CTFont {
        let font = CTFontCreateWithName("IBMPlexSansArabic-\(weight < .bold ? "SemiBold" : "Bold")" as CFString, size, nil)
        guard (CTFontCopyFamilyName(font) as String).contains("Plex") else { fatalError("font") }
        return font
    }
}

extension IntroSentence {
    @MainActor
    init(plex text: String, size wanted: Double, fitting space: Double) {
        let isArabic = text.unicodeScalars.contains { (0x600...0x6FF).contains($0.value) }
        let plain = text.trimmingCharacters(in: ["."])
        let first = Line(plain, size: wanted, isRightToLeft: isArabic)
        let line = first.width > space ? Line(plain, size: wanted * space / first.width, isRightToLeft: isArabic) : first
        (words, size, width, isRightToLeft) = (line.words, line.size, line.width, isArabic)
    }
}

@MainActor
struct Line {
    let words: [IntroWord]
    let width, size: Double
    let isRightToLeft: Bool

    init(_ text: String, size: Double, weight: NSFont.Weight = .bold, isRightToLeft: Bool = true) {
        self.size = size
        self.isRightToLeft = isRightToLeft
        var (x, placed) = (0.0, [IntroWord]())
        for part in text.split(separator: " ").map(String.init) {
            let shape = IntroWord.outline(part, font: Face.font(size, weight), isRightToLeft: isRightToLeft)
            let isLatin = part.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic }
            placed.append(IntroWord(path: shape.path, width: shape.width, isLatin: isLatin, x: isRightToLeft ? -x - shape.width : x))
            x += shape.width + size * 0.25
        }
        words = placed
        width = x - size * 0.25
    }

    func start(centeredAt x: Double) -> Double { isRightToLeft ? x + width / 2 : x - width / 2 }
}

struct Track {
    let first: CGPoint
    let steps: [(start: Double, length: Double, to: CGPoint)]

    func callAsFunction(_ t: Double) -> CGPoint {
        steps.reduce(first) { $0.mixed(with: $1.to, ramp(t, $1.start, $1.length).eased) }
    }
}

struct Move {
    let movement: QandeelMovement
    let start: Double
    var rate = 1.0
    var isMirrored = false
    var until = Double.infinity

    func pose(at time: Double) -> QandeelPose? {
        let moment = (time - start) / rate
        guard moment > 0, moment < movement.length, time < until else { return nil }
        let pose = movement.pose(at: moment)
        return isMirrored ? pose.mirrored : pose
    }
}

@MainActor
struct Kit {
    let colors = Theme.named(.sand).light
    let size: CGSize

    func color(_ ink: Ink) -> Color { Color(hex: colors[keyPath: ink]) }

    func page(_ context: GraphicsContext, glow: CGPoint, reach: Double) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color(\.page)))
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .radialGradient(Gradient(colors: [color(\.glow).opacity(0.55), color(\.glow).opacity(0)]), center: glow, startRadius: 0, endRadius: reach)
        )
    }

    func headline(
        _ text: String, size: Double, at place: CGPoint, t: Double, from: Double = -1, to: Double = .infinity, ink: Ink = \.ink, tints: Bool = true,
        weight: NSFont.Weight = .bold, isRightToLeft: Bool = true, in context: GraphicsContext
    ) {
        let line = Line(text, size: size, weight: weight, isRightToLeft: isRightToLeft)
        let start = line.start(centeredAt: place.x)
        for (index, word) in line.words.enumerated() {
            let shown = ramp(t, from + Double(index) * 0.07, 0.34)
            let gone = ramp(t, to, 0.22)
            guard shown > 0, gone < 1 else { continue }
            var context = context
            context.opacity *= min(1, shown * 1.6) * (1 - gone)
            context.translateBy(x: start + word.x, y: place.y + (1 - pop(shown)) * size * 0.5 - gone * size * 0.25)
            context.fill(word.path, with: .color(color(tints && word.isLatin ? \.english : ink)))
        }
    }

    func label(
        _ text: String, size: Double, at place: CGPoint, ink: Ink = \.dim, weight: NSFont.Weight = .medium, opacity: Double = 1, anchor: Double = 0.5,
        isRightToLeft: Bool = true, in context: GraphicsContext
    ) {
        guard opacity > 0 else { return }
        let shape = IntroWord.outline(text, font: Face.font(size, weight), isRightToLeft: isRightToLeft)
        var context = context
        context.opacity *= opacity
        context.translateBy(x: place.x - shape.width * anchor, y: place.y)
        context.fill(shape.path, with: .color(color(ink)))
    }

    func window(_ frame: CGRect, title: String, in context: GraphicsContext) {
        let shape = Path(roundedRect: frame, cornerRadius: 16)
        var shade = context
        shade.addFilter(.shadow(color: color(\.voice).opacity(0.16), radius: 16, y: 10))
        shade.fill(shape, with: .color(color(\.card)))
        let bar = frame.minY + 36
        context.stroke(Path { $0.move(to: CGPoint(x: frame.minX, y: bar)); $0.addLine(to: CGPoint(x: frame.maxX, y: bar)) }, with: .color(color(\.line)), lineWidth: 1)
        context.stroke(shape, with: .color(color(\.line)), lineWidth: 1.2)
        for index in 0..<3 {
            context.fill(Path(ellipseIn: CGRect(x: frame.maxX - 26 - Double(index) * 17, y: frame.minY + 13, width: 10, height: 10)), with: .color(color(\.line)))
        }
        label(title, size: 15, at: CGPoint(x: frame.midX, y: frame.minY + 23.5), weight: .semibold, in: context)
    }

    func caret(_ box: CGRect, t: Double, ink: Ink, opacity: Double = 1, in context: GraphicsContext) {
        guard opacity > 0 else { return }
        let blink = 0.55 + 0.45 * cos(t * 2 * .pi / 1.06)
        context.fill(Path(roundedRect: box, cornerRadius: box.width / 2), with: .color(color(ink).opacity(opacity * blink)))
    }

    func jelly(_ t: Double, radius: Double, moves: [Move], at: (Double) -> CGPoint) -> Qandeel {
        Qandeel(radius: radius, time: t) { time in
            var pose = QandeelPose()
            for move in moves { if let now = move.pose(at: time) { pose = now } }
            let place = at(time)
            let before = at(time - 0.04)
            pose[.tilt] += ((place.x - before.x) / 0.04 * 0.0011).kept(-0.9, 0.9)
            pose[.x] = place.x + pose[.across] * radius
            pose[.y] = place.y + pose[.down] * radius
            return pose
        }
    }

    struct Voice {
        static let bars: [(time: Double, tall: Double)] = [
            (0, 7), (0.1, 13), (0.2, 9), (0.36, 11), (0.46, 6), (0.7, 15), (0.8, 10), (0.9, 5), (1.1, 10), (1.2, 14), (1.3, 6), (1.5, 12), (1.6, 8),
        ]

        let start: Double
        let from: CGPoint
        var side = 1.0
        var ink: Ink = \.arabic
        var scale = 1.0

        func loudness(_ t: Double) -> Double {
            min(1, Self.bars.reduce(0) { $0 + $1.tall / 15 * exp(-pow((t - start - 0.6 - $1.time) / 0.11, 2)) })
        }
    }

    func draw(_ voice: Voice, t: Double, to body: Qandeel, in context: GraphicsContext) {
        let to = body.bell.place(1.15 * voice.side, -0.2)
        var bars = Path()
        for bar in Voice.bars {
            let part = ramp(t, voice.start + bar.time, 0.6)
            guard part > 0, part < 1 else { continue }
            let way = 1 - pow(1 - part, 1.3)
            let place = voice.from.mixed(with: to, way).moved(0, -sin(way * .pi) * 15 * voice.scale)
            let half = bar.tall * voice.scale * min(1, part * 6, (1 - part) * 5)
            bars.move(to: place.moved(0, -half))
            bars.addLine(to: place.moved(0, half))
        }
        context.stroke(bars, with: .color(color(voice.ink)), style: .round(4.2 * voice.scale))
    }

    func write(
        _ sentence: IntroSentence, at start: CGPoint, t: Double, from begin: Double, gap: Double = 0.28, long: Double = 0.85, body: Qandeel, in context: GraphicsContext
    ) -> Double {
        for index in sentence.words.indices {
            let time = begin + Double(index) * gap
            sentence.weave(index, at: start, time: t, from: time, to: time + long, colors: colors, in: context) { share in
                body.bell.root(-0.8.mixed(with: 0.8, share) * .pi / 2)
            }
        }
        let written = begin + Double(sentence.words.count - 1) * gap + long
        let flies = ramp(t, written - 0.35, 0.35)
        if flies > 0 {
            let end = sentence.end(from: start)
            let from = body.bell.place(0, 0.5)
            let dot = CGPoint(x: from.x.mixed(with: end.x, flies), y: from.y.mixed(with: end.y, flies * flies) - sin(flies * .pi) * sentence.size * 0.4)
            let reach = sentence.size * 0.085
            context.fill(Path(ellipseIn: CGRect(x: dot.x - reach, y: dot.y - reach, width: 2 * reach, height: 2 * reach)), with: .color(color(\.ink)))
        }
        return written
    }

    func start(_ sentence: IntroSentence, centeredAt x: Double, y: Double) -> CGPoint {
        CGPoint(x: x + (sentence.isRightToLeft ? 1 : -1) * sentence.width / 2, y: y)
    }

    func underline(_ sentence: IntroSentence, at start: CGPoint, t: Double, from: Double, in context: GraphicsContext) {
        for index in sentence.words.indices {
            sentence.underline(index, at: start, shown: ramp(t, from + Double(index) * 0.08, 0.4).eased, colors: colors, in: context)
        }
    }

    func picture(_ image: CGImage, in frame: CGRect, corner: Double, context: GraphicsContext) {
        let shape = Path(roundedRect: frame, cornerRadius: corner)
        var shade = context
        shade.addFilter(.shadow(color: color(\.voice).opacity(0.18), radius: 18, y: 12))
        shade.fill(shape, with: .color(color(\.card)))
        var inside = context
        inside.clip(to: shape)
        inside.draw(Image(decorative: image, scale: 2), in: frame)
    }

    func laptop(_ screen: CGRect, in context: GraphicsContext) {
        let lid = screen.insetBy(dx: -11, dy: -11)
        context.fill(Path(roundedRect: lid, cornerRadius: 20), with: .color(color(\.line)))
        context.fill(Path(roundedRect: screen, cornerRadius: 11), with: .color(color(\.card)))
        let deck = CGRect(x: lid.minX - 24, y: lid.maxY, width: lid.width + 48, height: 20)
        let shape = Path(roundedRect: deck, cornerRadii: RectangleCornerRadii(topLeading: 2, bottomLeading: 18, bottomTrailing: 18, topTrailing: 2))
        context.fill(shape, with: .color(color(\.card)))
        context.stroke(shape, with: .color(color(\.line)), lineWidth: 1.6)
        context.fill(Path(roundedRect: CGRect(x: deck.midX - 46, y: deck.minY, width: 92, height: 7), cornerRadius: 3.5), with: .color(color(\.line)))
    }

    func lock(at place: CGPoint, closes: Double, in context: GraphicsContext) {
        guard closes > 0 else { return }
        var context = context
        context.translateBy(x: place.x, y: place.y)
        let grown = max(0.01, pop(closes))
        context.scaleBy(x: grown, y: grown)
        context.fill(Path(ellipseIn: CGRect(x: -24, y: -24, width: 48, height: 48)), with: .color(color(\.accent)))
        let drop = (1 - ramp(closes, 0.6, 0.4)) * -5
        context.stroke(Path {
            $0.move(to: CGPoint(x: -6, y: 0 + drop)); $0.addLine(to: CGPoint(x: -6, y: -5 + drop))
            $0.addArc(center: CGPoint(x: 0, y: -5 + drop), radius: 6, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            $0.addLine(to: CGPoint(x: 6, y: 0))
        }, with: .color(color(\.card)), style: .round(3))
        context.fill(Path(roundedRect: CGRect(x: -10, y: -2, width: 20, height: 15), cornerRadius: 3.5), with: .color(color(\.card)))
    }
}

@MainActor
struct Keyboard {
    static let rows: [[(latin: String, arabic: String)]] = [
        [("Q", "ض"), ("W", "ص"), ("E", "ث"), ("R", "ق"), ("T", "ف"), ("Y", "غ"), ("U", "ع"), ("I", "ه"), ("O", "خ"), ("P", "ح"), ("[", "ج")],
        [("A", "ش"), ("S", "س"), ("D", "ي"), ("F", "ب"), ("G", "ل"), ("H", "ا"), ("J", "ت"), ("K", "ن"), ("L", "م"), (";", "ك"), ("'", "ط")],
        [("Z", "ئ"), ("X", "ء"), ("C", "ؤ"), ("V", "ر"), ("B", "لا"), ("N", "ى"), ("M", "ة"), (",", "و"), (".", "ز"), ("/", "ظ")],
    ]

    let kit: Kit
    let origin: CGPoint
    var pitch = 52.0

    func draw(pressed: [String: Double], option: Double, fade: Double = 0, in context: GraphicsContext) {
        let unit = pitch / 52
        let deck = CGRect(x: origin.x - 14, y: origin.y - 16, width: pitch * 11.5 + 22, height: pitch * 4 + 200)
        context.fill(Path(roundedRect: deck, cornerRadius: 24), with: .color(kit.color(\.rail)))
        context.stroke(Path(roundedRect: deck, cornerRadius: 24), with: .color(kit.color(\.line)), lineWidth: 1.2)
        var dim = context
        dim.opacity *= 1 - 0.55 * fade
        for (row, keys) in Self.rows.enumerated() {
            for (column, key) in keys.enumerated() {
                let frame = CGRect(
                    x: origin.x + Double(column) * pitch + [0, 0.25, 0.5][row] * pitch, y: origin.y + Double(row) * pitch, width: pitch - 6, height: pitch - 8
                )
                let down = pressed[key.latin] ?? 0
                let top = cap(frame, down: down, in: dim)
                kit.label(key.latin, size: 14 * unit, at: CGPoint(x: top.minX + 13 * unit, y: top.minY + 17 * unit), ink: down > 0.4 ? \.english : \.dim, weight: .semibold, isRightToLeft: false, in: dim)
                kit.label(key.arabic, size: 16 * unit, at: CGPoint(x: top.maxX - 13 * unit, y: top.maxY - 11 * unit), ink: \.ink, weight: .medium, in: dim)
            }
        }
        let y = origin.y + 3 * pitch
        let wide = CGRect(x: origin.x, y: y, width: pitch * 2.6, height: pitch - 8)
        let top = cap(wide, down: option, in: context)
        kit.label("option", size: 17, at: CGPoint(x: top.midX, y: top.midY + 6), ink: option > 0.4 ? \.link : \.ink, weight: .semibold, isRightToLeft: false, in: context)
        let command = cap(CGRect(x: wide.maxX + 6, y: y, width: pitch * 1.3, height: pitch - 8), down: 0, in: dim)
        kit.label("command", size: 12.5 * unit, at: CGPoint(x: command.midX, y: command.midY + 6), isRightToLeft: false, in: dim)
        _ = cap(CGRect(x: command.maxX + 6, y: y, width: Double(origin.x) + pitch * 11.5 - Double(command.maxX) - 12, height: pitch - 8), down: pressed[" "] ?? 0, in: dim)
    }

    @discardableResult
    private func cap(_ frame: CGRect, down: Double, in context: GraphicsContext) -> CGRect {
        context.fill(Path(roundedRect: frame.offsetBy(dx: 0, dy: 4), cornerRadius: 10), with: .color(kit.color(\.line)))
        let top = frame.offsetBy(dx: 0, dy: 4 * down)
        let shape = Path(roundedRect: top, cornerRadius: 10)
        context.fill(shape, with: .color(Color(hex: MarkInk.mix(kit.colors.card, kit.colors.wash, down))))
        context.stroke(shape, with: .color(down > 0.4 ? kit.color(\.accent) : kit.color(\.line)), lineWidth: 1 + down)
        return top
    }
}
