import EhkiCore
import SwiftUI

@MainActor
struct IntroStage {
    static let size = CGSize(width: 820, height: 340)
    private static let wordTime = 1.0

    let scene: IntroScene
    let keys: IntroKeys
    let isRightToLeft: Bool
    let theme: Theme
    let colors: ThemeColors
    let isSharp: Bool
    private let windowName: String
    private let sentence: IntroSentence
    private let start: CGPoint
    private let radius: Double
    private let cues: [IntroCue]
    private let writing: IntroCue

    init(scene: IntroScene, keys: IntroKeys, texts: IntroTexts, isRightToLeft: Bool, theme: Theme, scheme: ColorScheme, isSharp: Bool = false) {
        self.scene = scene
        self.keys = keys
        self.isRightToLeft = isRightToLeft
        self.theme = theme
        self.isSharp = isSharp
        colors = theme.colors(scheme)
        windowName = texts.find(scene == .keys ? "Messages" : "Notes")
        let story = IntroStory.text(scene, isArabic: isRightToLeft)
        let isLeft = !isRightToLeft
        switch scene {
        case .cursor, .languages:
            sentence = IntroSentence(story, size: 58, fitting: 640)
            start = CGPoint(x: Self.size.width / 2 + (sentence.isRightToLeft ? 1 : -1) * sentence.width / 2, y: 284)
            radius = 50
        case .keys:
            sentence = IntroSentence(story, size: 46, fitting: 400)
            start = CGPoint(x: isRightToLeft ? 448 : Self.size.width - 448, y: 200)
            radius = 48
        case .privacy:
            sentence = IntroSentence(story, size: 46, fitting: 400)
            start = CGPoint(x: Self.size.width / 2 + (isRightToLeft ? 1 : -1) * sentence.width / 2, y: 246)
            radius = 46
        }
        switch scene {
        case .cursor:
            writing = IntroCue(movement: .writing, start: 7.3, rate: 1.3)
            cues = [
                IntroCue(movement: .waiting, start: 1.7, rate: 0.65), IntroCue(movement: .hearing, start: 4.3, isMirrored: isLeft), writing,
                IntroCue(movement: .happy, start: 12.8),
            ]
        case .languages:
            writing = IntroCue(movement: .writing, start: 4.7, rate: 1.3)
            cues = [IntroCue(movement: .hearing, start: 0.5, rate: 0.7), IntroCue(movement: .hearing, start: 2.6, rate: 0.7, isMirrored: true), writing]
        case .keys:
            writing = IntroCue(movement: .writing, start: 5.6, rate: 1.2)
            cues = [
                IntroCue(movement: .travelling, start: 0, isMirrored: isLeft, until: 2), IntroCue(movement: .hearing, start: 2.5, isMirrored: isLeft),
                writing, IntroCue(movement: .happy, start: 10.5),
            ]
        case .privacy:
            writing = IntroCue(movement: .writing, start: 3.4, rate: 0.9)
            cues = [IntroCue(movement: .hearing, start: 0.4, isMirrored: isLeft), writing, IntroCue(movement: .unsure, start: 7.6, rate: 1.1)]
        }
    }

    var story: String { IntroStory.text(scene, isArabic: isRightToLeft) }

    func edgeMark(at time: Double) -> EdgeMarkState {
        guard scene == .keys else { return .ready }
        let now = time.truncatingRemainder(dividingBy: scene.length)
        return now < 1.4 ? .ready : now < 5.5 ? .listening : now < written ? .writing : .ready
    }

    func draw(in context: GraphicsContext, size: CGSize, time: Double) {
        let scale = min(size.height / Self.size.height, size.width / Self.size.width)
        let now = time.truncatingRemainder(dividingBy: scene.length)
        var context = context
        context.translateBy(x: (size.width - Self.size.width * scale) / 2, y: (size.height - Self.size.height * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        context.opacity = ramp(now, 0, 0.35) * (1 - ramp(now, scene.length - 0.35, 0.35))
        let side = size.width / scale / 2
        switch scene {
        case .cursor, .languages: page(now, scale, side, in: context)
        case .keys: pressing(now, scale, side, in: context)
        case .privacy: privacy(now, scale, side, in: context)
        }
    }

    private func page(_ t: Double, _ scale: Double, _ side: Double, in context: GraphicsContext) {
        let opens = scene == .cursor ? ramp(t, 1, 0.6).eased : 1
        var back = context
        back.opacity *= opens
        if opens > 0 { window(CGRect(x: 20, y: 14, width: 780, height: 312), in: back) }
        caret(t, at: start, opacity: opens * (1 - ramp(t, wordStart(0) - 0.1, 0.25)), in: context)
        let body = qandeel(t, scale, side)
        write(t, body, in: context)
        if scene == .languages {
            for index in sentence.words.indices {
                sentence.underline(index, at: start, shown: ramp(t, 9.5 + Double(index) * 0.1, 0.5).eased, colors: colors, in: context)
            }
        }
        caret(t, at: sentence.end(from: start).moved(way * sentence.size * 0.22, sentence.size * 0.07), opacity: ramp(t, written + 0.2, 0.3), in: context)
        draw(body, t, in: context)
        for voice in voices { draw(voice, t, side, body, in: context) }
    }

    private func pressing(_ t: Double, _ scale: Double, _ side: Double, in context: GraphicsContext) {
        window(CGRect(x: isRightToLeft ? 24 : 334, y: 14, width: 462, height: 312), in: context)
        caret(t, at: start, opacity: 1 - ramp(t, wordStart(0) - 0.1, 0.25), in: context)
        let body = qandeel(t, scale, side)
        keycap(down: down(t), in: context)
        write(t, body, in: context)
        draw(body, t, in: context)
        for voice in voices { draw(voice, t, side, body, in: context) }
        pill(t, at: CGPoint(x: isRightToLeft ? 255 : 565, y: 282), in: context)
    }

    private func privacy(_ t: Double, _ scale: Double, _ side: Double, in context: GraphicsContext) {
        laptop(CGRect(x: 150, y: 20, width: 520, height: 270), in: context)
        let locks = ramp(t, 10.8, 0.6).eased
        if locks > 0 {
            let box = CGRect(x: 410 - sentence.width / 2 - 24 + way * sentence.size * 0.14, y: start.y - sentence.size * 0.98, width: sentence.width + 48, height: sentence.size * 1.5)
            context.stroke(Path(roundedRect: box, cornerRadius: 12).trimmedPath(from: 0, to: locks), with: .color(Color(hex: colors.accent)), style: .round(2))
            var lock = context
            let grown = ramp(t, 11.2, 0.3)
            let size = grown * (1 + 0.25 * sin(ramp(t, 11.5, 0.35) * .pi))
            lock.translateBy(x: way > 0 ? box.maxX : box.minX, y: box.minY)
            lock.scaleBy(x: max(0.01, size), y: max(0.01, size))
            lock.fill(Path(ellipseIn: CGRect(x: -17, y: -17, width: 34, height: 34)), with: .color(Color(hex: colors.accent)))
            let sign = Text(Image(systemName: t < 11.6 ? "lock.open.fill" : "lock.fill")).font(.system(size: 16, weight: .semibold))
            lock.draw(sign.foregroundStyle(Color(hex: colors.card)), at: .zero)
        }
        let body = qandeel(t, scale, side)
        write(t, body, in: context)
        draw(body, t, in: context)
        for voice in voices { draw(voice, t, side, body, in: context) }
        leftovers(t, body, in: context)
    }
}

extension IntroStage {
    private var way: Double { sentence.isRightToLeft ? -1 : 1 }
    private var gap: Double { min(0.42, 1.5 / Double(max(1, sentence.words.count - 1))) }
    private func wordStart(_ index: Int) -> Double { writing.moment(1.44) + Double(index) * gap }
    private var written: Double { max(writing.moment(3.32), wordStart(sentence.words.count - 1) + Self.wordTime) }

    private func wake(_ t: Double) -> Double {
        switch scene {
        case .cursor: ramp(t, 0.9, 0.9).eased
        case .privacy: 1 - ramp(t, 12.9, 1.1).eased
        case .languages, .keys: 1
        }
    }

    private func body(at t: Double, _ side: Double) -> QandeelPose {
        var pose = QandeelPose()
        for cue in cues { if let now = cue.pose(at: t) { pose = now } }
        let end = sentence.end(from: start).x
        let moves = ramp(t, wordStart(0) - 0.2, written - wordStart(0)).eased
        let middle = Self.size.width / 2
        switch scene {
        case .cursor, .languages:
            let first = scene == .languages ? middle : middle.mixed(with: start.x + way * 30, ramp(t, 1, 0.8).eased)
            pose[.x] = first.mixed(with: end - way * 6, moves)
            pose[.y] = scene == .languages ? 108 : 166.0.mixed(with: 108, ramp(t, 1, 0.8).eased)
            pose[.tilt] += way * 0.28 * sin(moves * .pi)
        case .keys:
            let trip = t < 2 ? pose[.trip] : 1
            pose[.x] = (middle - keySide * (min(side, 520) + 80)).mixed(with: keyPlace, trip)
            pose[.y] = 118 + 9 * down(t)
        case .privacy:
            pose[.x] = middle
            pose[.y] = 92
        }
        pose[.x] += pose[.across] * radius
        pose[.y] += pose[.down] * radius
        return pose
    }

    private var keySide: Double { isRightToLeft ? -1 : 1 }
    private var keyPlace: Double { isRightToLeft ? 648 : 172 }

    func qandeel(_ t: Double, _ scale: Double, _ side: Double = 410) -> Qandeel {
        let wake = wake(t)
        let asleep = scene == .cursor ? 150 / scale * QandeelBell.unit / (2 * MarkForm.large.reach) : radius
        return Qandeel(radius: asleep.mixed(with: radius, wake), time: t, wake: wake, sharpness: scale) { body(at: $0, side) }
    }

    func wordsBox(at t: Double) -> CGRect {
        sentence.words.indices.filter { t >= wordStart($0) + Self.wordTime }.reduce(CGRect.null) { box, index in
            let word = sentence.words[index]
            return box.union(word.path.boundingRect.offsetBy(dx: start.x + word.x, dy: start.y))
        }
    }

    private func draw(_ body: Qandeel, _ t: Double, in context: GraphicsContext) {
        body.draw(in: context, colors: colors, loudness: loudness(t))
    }

    private func loudness(_ t: Double) -> Double {
        var sum = 0.0
        for voice in voices {
            for bar in voice.bars { sum += bar.tall / 15 * exp(-pow((t - voice.start - bar.time * voice.rate) / 0.11, 2)) }
        }
        return min(1, sum)
    }

    private func down(_ t: Double) -> Double {
        func tap(_ start: Double) -> Double { ramp(t, start, 0.12).eased * (1 - ramp(t, start + 0.2, 0.14).eased) }
        return switch keys.style {
        case .hold: ramp(t, 1.3, 0.14).eased * (1 - ramp(t, 5.4, 0.14).eased)
        case .press: max(tap(1.3), tap(5.3))
        case .doublePress: max(tap(1), tap(1.36), tap(5.3))
        }
    }

    private func write(_ t: Double, _ body: Qandeel, in context: GraphicsContext) {
        for index in sentence.words.indices {
            let begin = wordStart(index)
            sentence.weave(index, at: start, time: t, from: begin, to: begin + Self.wordTime, colors: colors, in: context) { share in
                body.bell.root(-0.8.mixed(with: 0.8, share) * .pi / 2)
            }
        }
        let flies = ramp(t, written - 0.45, 0.45)
        guard flies > 0 else { return }
        let end = sentence.end(from: start)
        let after = max(0, t - written)
        let bounce = abs(sin(after * 13)) * 0.2 * sentence.size * exp(-after * 8)
        let place = body.bell.place(0, 0.5)
        let hop = sin(flies * .pi) * sentence.size * 0.4 + bounce
        let across = place.x.mixed(with: end.x, flies)
        let down = place.y.mixed(with: end.y, flies * flies) - hop
        let dot = CGPoint(x: across, y: down)
        let reach = sentence.size * 0.085
        context.fill(Path(ellipseIn: CGRect(x: dot.x - reach, y: dot.y - reach, width: 2 * reach, height: 2 * reach)), with: .color(Color(hex: colors.ink)))
    }

    private struct Voice {
        static let whole: [(time: Double, tall: Double)] = [
            (0.72, 7), (0.82, 13), (0.92, 9), (1.08, 11), (1.18, 6), (1.42, 15), (1.52, 10), (1.62, 5), (1.82, 10), (1.92, 14), (2.02, 6),
        ]

        let start: Double
        var rate = 1.0
        let side: Double
        var bars = whole
    }

    private var voices: [Voice] {
        switch scene {
        case .cursor: [Voice(start: 2.5, side: -way, bars: Array(Voice.whole.prefix(2))), Voice(start: 4.3, side: -way)]
        case .languages: [Voice(start: 0.5, rate: 0.7, side: 1), Voice(start: 2.6, rate: 0.7, side: -1)]
        case .keys: [Voice(start: 2.5, side: -way)]
        case .privacy: [Voice(start: 0.4, side: -way)]
        }
    }

    private func draw(_ voice: Voice, _ t: Double, _ reach: Double, _ body: Qandeel, in context: GraphicsContext) {
        let side = voice.side
        let isEnglish = scene == .languages ? side < 0 : !isRightToLeft
        let to = body.bell.place(1.15 * side, -0.2)
        let from = CGPoint(x: Self.size.width / 2 + side * (reach + 10), y: 84)
        var bars = Path()
        for bar in voice.bars {
            let part = ramp(t, voice.start + bar.time * voice.rate - 0.6, 0.6)
            guard part > 0, part < 1 else { continue }
            let way = 1 - pow(1 - part, 1.3)
            let place = from.mixed(with: to, way).moved(0, -sin(way * .pi) * 15)
            let half = bar.tall * min(1, part * 6, (1 - part) * 5)
            bars.move(to: place.moved(0, -half))
            bars.addLine(to: place.moved(0, half))
        }
        context.stroke(bars, with: .color(Color(hex: isEnglish ? colors.english : colors.arabic)), style: .round(4))
    }

    private func leftovers(_ t: Double, _ body: Qandeel, in context: GraphicsContext) {
        let gone = ramp(t, 8.2, 1.1)
        let comes = ramp(t, 6.9, 0.4).eased
        guard comes > 0, gone < 1 else { return }
        for index in 0..<8 {
            let angle = Double(index) / 8 * 2 * .pi + t * 0.7
            let place = CGPoint(x: Self.size.width / 2 + cos(angle) * (150 + 46 * gone), y: 96 + sin(angle) * (52 + 16 * gone))
            let half = (5 + Double(index * 5 % 7)) * comes * (1 - gone)
            var bar = context
            bar.opacity *= comes * (1 - gone)
            bar.stroke(
                Path { $0.move(to: place.moved(0, -half)); $0.addLine(to: place.moved(0, half)) },
                with: .color(Color(hex: MarkInk.mix(colors.english, colors.arabic, Double(index) / 7))), style: .round(4)
            )
        }
    }

    private var edge: Color { Color(hex: isSharp ? colors.ink : colors.line) }

    private func window(_ frame: CGRect, in context: GraphicsContext) {
        let shape = Path(roundedRect: frame, cornerRadius: 12)
        context.fill(Path(roundedRect: frame.offsetBy(dx: 0, dy: 4), cornerRadius: 12), with: .color(.black.opacity(0.08)))
        context.fill(shape, with: .color(Color(hex: colors.card)))
        context.stroke(Path { path in
            path.move(to: CGPoint(x: frame.minX, y: frame.minY + 32))
            path.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + 32))
        }, with: .color(edge), lineWidth: 1)
        context.stroke(shape, with: .color(edge), lineWidth: 1)
        for index in 0..<3 {
            let x = isRightToLeft ? frame.maxX - 22 - Double(index) * 16 : frame.minX + 14 + Double(index) * 16
            context.fill(Path(ellipseIn: CGRect(x: x, y: frame.minY + 12, width: 9, height: 9)), with: .color(edge))
        }
        let name = Text(verbatim: windowName).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: isSharp ? colors.ink : colors.dim))
        context.draw(name, at: CGPoint(x: frame.midX, y: frame.minY + 16))
    }

    private func caret(_ t: Double, at place: CGPoint, opacity: Double, in context: GraphicsContext) {
        guard opacity > 0 else { return }
        let box = sentence.caret(at: place)
        let blink = 0.55 + 0.45 * cos(t * 2 * .pi / 1.06)
        context.fill(
            Path(roundedRect: box, cornerRadius: box.width / 2), with: .color(Color(hex: isRightToLeft ? colors.arabic : colors.english).opacity(opacity * blink))
        )
    }

    private func keycap(down: Double, in context: GraphicsContext) {
        let base = CGRect(x: keyPlace - 106, y: 232, width: 212, height: 76)
        context.fill(Path(roundedRect: base, cornerRadius: 14), with: .color(edge))
        let top = CGRect(x: base.minX, y: base.minY - 8 + 7 * down, width: base.width, height: 72)
        let shape = Path(roundedRect: top, cornerRadius: 14)
        context.fill(shape, with: .color(Color(hex: MarkInk.mix(colors.card, colors.wash, down))))
        context.stroke(shape, with: .color(down > 0.5 ? Color(hex: colors.accent) : edge), lineWidth: 1 + down)
        let label = context.resolve(Text(verbatim: keys.title).font(.system(size: 22, weight: .semibold)).foregroundStyle(Color(hex: colors.ink)))
        let size = label.measure(in: CGSize(width: 2000, height: 60))
        let fit = min(1, (top.width - 24) / size.width)
        var text = context
        text.translateBy(x: top.midX, y: top.midY)
        text.scaleBy(x: fit, y: fit)
        text.draw(label, at: .zero)
    }

    private func pill(_ t: Double, at center: CGPoint, in context: GraphicsContext) {
        let shown = ramp(t, 1.4, 0.2) * (1 - ramp(t, written + 1.2, 0.3))
        guard shown > 0 else { return }
        var context = context
        context.opacity *= shown
        func label(_ text: String, _ color: Int, weight: Font.Weight = .medium) -> GraphicsContext.ResolvedText {
            context.resolve(Text(verbatim: text).font(.system(size: 14, weight: weight).monospacedDigit()).foregroundStyle(Color(hex: color)))
        }
        let labels: [GraphicsContext.ResolvedText] = if t < 5.5 {
            [label(windowName, colors.ink), label("0:0\(Int((t - 1.4).kept(0, 9)))", colors.dim)]
        } else if t < written {
            [label(String(localized: "Writing…"), colors.ink)]
        } else {
            [label(String(localized: "Done"), colors.good, weight: .semibold)]
        }
        let sizes = labels.map { $0.measure(in: CGSize(width: 400, height: 40)) }
        let wide = 7 + 36 + 17 + sizes.reduce(0) { $0 + $1.width + 10 }
        let box = CGRect(x: center.x - wide / 2, y: center.y - 25, width: wide, height: 50)
        context.fill(Path(roundedRect: box.offsetBy(dx: 0, dy: 3), cornerRadius: 25), with: .color(.black.opacity(0.16)))
        context.fill(Path(roundedRect: box, cornerRadius: 25), with: .color(Color(hex: colors.card)))
        context.stroke(Path(roundedRect: box, cornerRadius: 25), with: .color(Color(hex: colors.ink).opacity(isSharp ? 1 : 0.22)), lineWidth: 1)
        let way = isRightToLeft ? -1.0 : 1
        var x = (isRightToLeft ? box.maxX : box.minX) + way * 25
        context.withCGContext { context in
            context.translateBy(x: x - 18, y: center.y - 18)
            context.fitMark(in: CGSize(width: 36, height: 36), reach: 46)
            context.saveGState()
            if t >= 5.5, t < written { context.rotate(by: (t - 5.5) / LayerPictureView.turnTime * 2 * .pi) }
            context.markSolid(colors.mark.sharp, hole: (33, 21.5, 21), grow: 1)
            context.restoreGState()
            if t < 5.5 {
                let level = t > 2.9 && t < 4.7 ? 0.25 + 0.6 * abs(sin(t * 8.3) * cos(t * 2.7)) : 0
                context.markBars(MarkShape.spoken(level), width: 5, color: MarkInk.color(colors.voice))
            } else {
                PillMark.draw(t < written ? .thinking : .done, colors, in: context)
            }
        }
        x += way * 28
        for (label, size) in zip(labels, sizes) {
            context.draw(label, at: CGPoint(x: x + way * size.width / 2, y: center.y))
            x += way * (size.width + 10)
        }
    }

    private func laptop(_ screen: CGRect, in context: GraphicsContext) {
        let lid = screen.insetBy(dx: -9, dy: -9)
        context.fill(Path(roundedRect: lid, cornerRadius: 16), with: .color(edge))
        context.fill(Path(roundedRect: screen, cornerRadius: 8), with: .color(Color(hex: colors.card)))
        let deck = CGRect(x: lid.minX - 50, y: lid.maxY, width: lid.width + 100, height: 17)
        let shape = Path(
            roundedRect: deck, cornerRadii: RectangleCornerRadii(topLeading: 2, bottomLeading: 15, bottomTrailing: 15, topTrailing: 2)
        )
        context.fill(shape, with: .color(Color(hex: colors.card)))
        context.stroke(shape, with: .color(edge), lineWidth: 1.5)
        context.fill(Path(roundedRect: CGRect(x: deck.midX - 44, y: deck.minY, width: 88, height: 6), cornerRadius: 3), with: .color(edge))
    }

    private func ramp(_ t: Double, _ start: Double, _ length: Double) -> Double { ((t - start) / length).kept(0, 1) }
}
