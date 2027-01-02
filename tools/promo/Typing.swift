import SwiftUI

struct Layout {
    let size: CGSize
    let isWide: Bool
    let title: CGPoint
    let titleSize, titleStep: Double
    let window: CGRect
    let baseline: Double
    let hover: Double
    let keys: CGPoint
    let pitch: Double
    let screen: CGRect
    let bubble: CGPoint

    static let tall = Layout(
        size: CGSize(width: 540, height: 960), isWide: false, title: CGPoint(x: 270, y: 198), titleSize: 58, titleStep: 68,
        window: CGRect(x: 32, y: 310, width: 476, height: 270), baseline: 541, hover: 397, keys: CGPoint(x: -22, y: 660), pitch: 52,
        screen: CGRect(x: 60, y: 320, width: 420, height: 270), bubble: CGPoint(x: 270, y: 676)
    )
    static let wide = Layout(
        size: CGSize(width: 960, height: 540), isWide: true, title: CGPoint(x: 742, y: 168), titleSize: 50, titleStep: 68,
        window: CGRect(x: 40, y: 44, width: 490, height: 270), baseline: 276, hover: 132, keys: CGPoint(x: 206, y: 350), pitch: 47,
        screen: CGRect(x: 72, y: 66, width: 420, height: 300), bubble: CGPoint(x: 285, y: 394)
    )
}

@MainActor
struct Typing {
    static let length = 32.0
    private static let typed = Array("hfujgd hg")
    private static let pace = 0.16

    enum Cue {
        static let sweep = 2.75, press = 3.9, voice = 4.0, writing = 6.2, release = 6.7, apps = 12.3, app = 2.15, english = 18.75, home = 24.125, end = 27.89
    }

    static func keyTime(_ index: Int) -> Double { Double(index - 2) * pace + 0.12 }

    private struct App {
        let title, text: String
        let start: Double
    }

    private static let apps = [
        App(title: "Messages", text: "أنا جاي في الطريق.", start: Cue.apps), App(title: "Claude", text: "لخّصلي الـ report ده.", start: Cue.apps + Cue.app),
        App(title: "Chrome", text: "نراجع الـ design بكرة.", start: Cue.apps + 2 * Cue.app),
    ]

    let kit: Kit
    let layout: Layout

    init(_ layout: Layout) {
        self.layout = layout
        kit = Kit(size: layout.size)
    }

    private var middle: Double { layout.window.midX }
    private var right: Double { layout.window.maxX - 88 }
    private var left: Double { layout.window.minX + 92 }
    private var last: CGPoint { layout.isWide ? CGPoint(x: 250, y: 230) : CGPoint(x: 270, y: 232) }

    private var track: Track {
        var steps: [(start: Double, length: Double, to: CGPoint)] = [
            (Cue.sweep - 0.3, 0.28, CGPoint(x: right + 20, y: layout.hover - 12)), (Cue.sweep, 0.42, CGPoint(x: left - 6, y: layout.baseline - 34)),
            (Cue.sweep + 0.5, 0.6, CGPoint(x: middle + 60, y: layout.hover)), (Cue.writing, 0.6, CGPoint(x: right, y: layout.hover)),
            (Cue.writing + 1.1, 1.9, CGPoint(x: left + 8, y: layout.hover)),
        ]
        for app in Self.apps {
            steps.append((app.start - 0.15, 0.55, CGPoint(x: right, y: layout.hover)))
            steps.append((app.start + 0.6, 0.9, CGPoint(x: left + 20, y: layout.hover)))
        }
        steps.append((Cue.english - 0.1, 0.8, CGPoint(x: left + 10, y: layout.hover)))
        steps.append((Cue.english + 2.5, 1.5, CGPoint(x: right, y: layout.hover)))
        steps.append((Cue.home - 0.1, 0.8, CGPoint(x: layout.screen.midX, y: layout.screen.minY + 80)))
        steps.append((Cue.end - 0.1, 0.6, last))
        return Track(first: CGPoint(x: right, y: layout.hover), steps: steps)
    }

    private var moves: [Move] {
        var moves = [
            Move(movement: .unsure, start: 0.55, rate: 0.8), Move(movement: .hearing, start: Cue.voice + 0.1, rate: 0.72),
            Move(movement: .writing, start: Cue.writing, rate: 0.8), Move(movement: .happy, start: 9.75, rate: 0.8),
        ]
        for app in Self.apps { moves.append(Move(movement: .writing, start: app.start, rate: 0.42)) }
        moves.append(Move(movement: .hearing, start: Cue.english + 0.5, rate: 0.6, isMirrored: true))
        moves.append(Move(movement: .writing, start: Cue.english + 2.1, rate: 0.6, isMirrored: true))
        moves.append(Move(movement: .waiting, start: Cue.home + 0.2, rate: 0.72))
        moves.append(Move(movement: .happy, start: Cue.end + 0.15, rate: 0.95))
        return moves
    }

    private var said: [Kit.Voice] {
        let out = layout.isWide ? CGPoint(x: 620, y: layout.hover - 20) : CGPoint(x: 560, y: layout.hover - 30)
        return [
            Kit.Voice(start: Cue.voice, from: out),
            Kit.Voice(start: Cue.english + 0.35, from: layout.bubble.moved(-30, -44), side: 0.2),
        ]
    }

    func draw(_ t: Double, in context: GraphicsContext) {
        let track = track
        let big = ramp(t, Cue.end - 0.1, 0.7).eased
        let small = ramp(t, Cue.home, 0.6).eased
        let radius = 42.0.mixed(with: 49, small).mixed(with: layout.isWide ? 98 : 88, big)
        let body = kit.jelly(t, radius: radius, moves: moves) { track($0) }
        kit.page(context, glow: CGPoint(x: layout.window.midX, y: layout.isWide ? 250 : 420.0.mixed(with: 330, big)), reach: layout.isWide ? 480 : 430)
        titles(t, context)
        keyboard(t, context)
        if t < Cue.apps + 1 { chat(t, body, context) }
        for app in Self.apps where t > app.start - 0.2 && t < app.start + Cue.app + 0.6 { show(app, t, body, context) }
        if t > Cue.english - 0.3, t < Cue.home + 0.6 { english(t, body, context) }
        if t > Cue.home - 0.2, t < Cue.end + 0.6 { privacy(t, body, context) }
        if t > Cue.end { end(t, context) }
        let loudness = said.map { $0.loudness(t) }.max() ?? 0
        body.draw(in: context, colors: kit.colors, loudness: max(loudness, big * 0.3))
        for voice in said { kit.draw(voice, t: t, to: body, in: context) }
        pills(t, context)
    }

    private func pills(_ t: Double, _ context: GraphicsContext) {
        let place = CGPoint(x: middle, y: Double(layout.window.maxY) + (layout.isWide ? 16 : 40))
        pill("Slack", t, Cue.press + 0.05, Cue.release, 9.5, Cue.apps - 0.3, at: place, context)
    }

    private func pill(_ app: String, _ t: Double, _ from: Double, _ writes: Double, _ done: Double, _ to: Double, at place: CGPoint, _ context: GraphicsContext) {
        let shown = ramp(t, from, 0.2) * (1 - ramp(t, to, 0.25))
        guard shown > 0 else { return }
        let texts: [(String, Ink)] = t < writes ? [(app, \.ink), ("0:0\(Int(t - from))", \.dim)] : t < done ? [("بيكتب…", \.ink)] : [("تمام", \.good)]
        let widths = texts.map { IntroWord.outline($0.0, font: Face.font(17, .semibold), isRightToLeft: true).width }
        let wide = 62 + widths.reduce(0) { $0 + $1 + 11 }
        var context = context
        context.opacity *= shown
        context.translateBy(x: place.x, y: place.y + (1 - shown) * 8)
        let box = Path(roundedRect: CGRect(x: -wide / 2, y: -27, width: wide, height: 54), cornerRadius: 27)
        var shade = context
        shade.addFilter(.shadow(color: kit.color(\.voice).opacity(0.22), radius: 8, y: 4))
        shade.fill(box, with: .color(kit.color(\.card)))
        context.stroke(box, with: .color(kit.color(\.ink).opacity(0.2)), lineWidth: 1)
        context.withCGContext { context in
            context.translateBy(x: wide / 2 - 47, y: -20)
            context.fitMark(in: CGSize(width: 40, height: 40), reach: 46)
            context.saveGState()
            if t >= writes, t < done { context.rotate(by: (t - writes) * 1.6) }
            context.markSolid(kit.colors.mark.sharp, hole: (33, 21.5, 21), grow: 1)
            context.restoreGState()
            let level = 0.35 + 0.65 * (said[0].loudness(t))
            let quiet = MarkShape.threeBars.map { ($0.x, $0.half * (t < writes ? level * 1.3 : 0.5)) }
            context.markBars(quiet, width: 5.4, color: MarkInk.color(kit.colors.voice))
        }
        var x = wide / 2 - 58
        for (text, width) in zip(texts, widths) {
            kit.label(text.0, size: 17, at: CGPoint(x: x, y: 6), ink: text.1, weight: .semibold, anchor: 1, in: context)
            x -= width + 11
        }
    }

    private func titles(_ t: Double, _ context: GraphicsContext) {
        func pair(_ first: String, _ second: String, _ from: Double, _ to: Double, ink: Ink = \.arabic) {
            guard t > from, t < to + 0.3 else { return }
            kit.headline(first, size: layout.titleSize, at: layout.title, t: t, from: from, to: to, tints: false, in: context)
            kit.headline(second, size: layout.titleSize, at: layout.title.moved(0, layout.titleStep), t: t, from: from + 0.14, to: to, ink: ink, tints: false, in: context)
        }
        pair("نسيت تغيّر", "اللغة تاني؟", -2, 3.1)
        pair("سيب الكيبورد", "واحكي.", 3.35, 8.9)
        pair("العربي عربي،", "والإنجليزي إنجليزي.", 9.15, Cue.apps - 0.25, ink: \.english)
        pair("في أي مكان", "بتكتب فيه.", Cue.apps, Cue.english - 0.3)
        pair("عايزها إنجليزي؟", "قولها عربي.", Cue.english, Cue.home - 0.3)
        pair("صوتك مش بيخرج", "من الماك.", Cue.home, Cue.end - 0.1)
    }

    private func holds(_ t: Double) -> Double {
        func press(_ start: Double, _ end: Double) -> Double { ramp(t, start, 0.1).eased * (1 - ramp(t, end, 0.12).eased) }
        return Self.apps.reduce(press(Cue.press, Cue.release)) { max($0, press($1.start + 0.05, $1.start + 0.5)) }
    }

    private func keyboard(_ t: Double, _ context: GraphicsContext) {
        let away = ramp(t, Cue.english - 0.35, 0.5).eased
        guard away < 1 else { return }
        var pressed: [String: Double] = [:]
        for (index, key) in Self.typed.enumerated() where index >= 1 {
            let age = t - Self.keyTime(index)
            let name = String(key).uppercased()
            pressed[name] = max(pressed[name] ?? 0, ramp(age, 0, 0.03) * (1 - ramp(age, 0.09, 0.1)))
        }
        Keyboard(kit: kit, origin: layout.keys.moved(0, away * (layout.size.height - layout.keys.y + 40)), pitch: layout.pitch)
            .draw(pressed: pressed, option: holds(t), fade: ramp(t, 3.3, 0.5), in: context)
    }

    private func chat(_ t: Double, _ body: Qandeel, _ context: GraphicsContext) {
        let gone = ramp(t, Cue.apps - 0.1, 0.5).eased
        let frame = layout.window.offsetBy(dx: -gone * 620, dy: 0)
        kit.window(frame, title: "Slack", in: context)
        var inside = context
        inside.translateBy(x: -gone * 620, y: 0)
        letters(t, inside)
        let sentence = IntroSentence(plex: "ابعتلي الـ file قبل ما أنزل.", size: 60, fitting: 404)
        let start = kit.start(sentence, centeredAt: middle + 6, y: layout.baseline)
        kit.caret(sentence.caret(at: start), t: t, ink: \.arabic, opacity: ramp(t, 3.5, 0.2) * (1 - ramp(t, 7.2, 0.2)), in: inside)
        let written = kit.write(sentence, at: start, t: t, from: 7.3, gap: 0.27, body: body, in: inside)
        kit.underline(sentence, at: start, t: t, from: written + 0.1, in: inside)
    }

    private func letters(_ t: Double, _ context: GraphicsContext) {
        guard t < Cue.sweep + 1.6 else { return }
        let font = Face.font(54)
        var x = Double(layout.window.minX) + 30
        for (index, letter) in Self.typed.enumerated() {
            let text = String(letter)
            let shape = IntroWord.outline(text == " " ? "\u{00A0}" : text, font: font, isRightToLeft: false)
            if t >= Self.keyTime(index) {
                let share = (x - layout.window.minX) / layout.window.width
                let age = max(0, t - Cue.sweep - 0.34 * (1 - share))
                var context = context
                context.opacity *= 1 - ramp(age, 0.35, 0.4)
                context.translateBy(
                    x: x + shape.width / 2 - age * (150 + 190 * hash(index)), y: layout.baseline - 18 - age * (210 + 130 * hash(index + 20)) + age * age * 620
                )
                context.rotate(by: .radians(-age * (3 + 5 * hash(index + 40))))
                context.translateBy(x: -shape.width / 2, y: 18)
                context.fill(shape.path, with: .color(kit.color(\.ink)))
            }
            if t >= Self.keyTime(index) { x += shape.width }
        }
        kit.caret(CGRect(x: x + 4, y: layout.baseline - 44, width: 3.4, height: 56), t: t < 1.3 ? 0 : t - 1.3, ink: \.english, opacity: 1 - ramp(t, Cue.sweep, 0.15), in: context)
    }

    private func enters(_ part: Double) -> CGPoint { layout.isWide ? CGPoint(x: 0, y: -part * 350) : CGPoint(x: part * 620, y: 0) }

    private func show(_ app: App, _ t: Double, _ body: Qandeel, _ context: GraphicsContext) {
        let comes = 1 - ramp(t, app.start - 0.1, 0.5).eased
        let gone = ramp(t, app.start + Cue.app - 0.1, 0.5).eased
        let away = enters(comes).moved(-gone * 620, 0)
        kit.window(layout.window.offsetBy(dx: away.x, dy: away.y), title: app.title, in: context)
        var inside = context
        inside.translateBy(x: away.x, y: away.y)
        let sentence = IntroSentence(plex: app.text, size: 52, fitting: 404)
        let start = kit.start(sentence, centeredAt: middle + 6, y: layout.baseline)
        kit.caret(sentence.caret(at: start), t: 0, ink: \.arabic, opacity: 1 - ramp(t, app.start + 0.55, 0.15), in: inside)
        _ = kit.write(sentence, at: start, t: t, from: app.start + 0.6, gap: 0.13, long: 0.62, body: body, in: inside)
    }

    private func english(_ t: Double, _ body: Qandeel, _ context: GraphicsContext) {
        let comes = 1 - ramp(t, Cue.english - 0.1, 0.5).eased
        let gone = ramp(t, Cue.home - 0.2, 0.35)
        var context = context
        context.opacity *= 1 - gone
        let away = enters(comes)
        kit.window(layout.window.offsetBy(dx: away.x, dy: away.y), title: "Safari", in: context)
        let sentence = IntroSentence(plex: "I’ll send it tonight.", size: 50, fitting: 404)
        let start = kit.start(sentence, centeredAt: middle - 6, y: layout.baseline)
        kit.caret(sentence.caret(at: start).offsetBy(dx: away.x, dy: away.y), t: t, ink: \.english, opacity: 1 - ramp(t, Cue.english + 2.6, 0.15), in: context)
        _ = kit.write(sentence, at: start, t: t, from: Cue.english + 2.75, gap: 0.25, body: body, in: context)
        bubble("هبعتهالك بالليل.", ramp(t, Cue.english + 0.05, 0.35), t, context)
        kit.label("اختياري، ومقفول لحد ما تشغله", size: 21, at: layout.bubble.moved(0, 78), weight: .semibold, opacity: ramp(t, Cue.english + 0.7, 0.3), in: context)
    }

    private func bubble(_ text: String, _ shown: Double, _ t: Double, _ context: GraphicsContext) {
        guard shown > 0 else { return }
        let line = Line(text, size: 33, weight: .semibold)
        let width = line.width + 112
        var context = context
        context.translateBy(x: layout.bubble.x, y: layout.bubble.y)
        context.scaleBy(x: max(0.01, pop(shown)), y: max(0.01, pop(shown)))
        let box = CGRect(x: -width / 2, y: -34, width: width, height: 68)
        context.fill(Path(roundedRect: box, cornerRadius: 34), with: .color(kit.color(\.wash)))
        kit.headline(text, size: 33, at: CGPoint(x: -32, y: 11), t: 9, ink: \.link, weight: .semibold, in: context)
        var bars = Path()
        let loud = said[1].loudness(t + 0.5)
        for (index, half) in [5.0, 11, 7, 13, 5].enumerated() {
            let x = width / 2 - 56 + Double(index) * 7.5
            let half = half * (0.5 + 0.7 * loud)
            bars.move(to: CGPoint(x: x, y: -half)); bars.addLine(to: CGPoint(x: x, y: half))
        }
        context.stroke(bars, with: .color(kit.color(\.arabic)), style: .round(3.8))
    }

    private func privacy(_ t: Double, _ body: Qandeel, _ context: GraphicsContext) {
        let comes = ramp(t, Cue.home - 0.1, 0.55).eased
        let gone = ramp(t, Cue.end - 0.05, 0.35).eased
        var context = context
        context.opacity *= comes * (1 - gone)
        context.translateBy(x: 0, y: (1 - comes) * 60 + gone * 40)
        kit.laptop(layout.screen, in: context)
        let sentence = IntroSentence(plex: "سرّك في بير.", size: 46, fitting: 360)
        let start = kit.start(sentence, centeredAt: Double(layout.screen.midX) + 4, y: Double(layout.screen.maxY) - 30)
        _ = kit.write(sentence, at: start, t: t, from: Cue.home + 0.75, gap: 0.2, long: 0.75, body: body, in: context)
        kit.lock(at: CGPoint(x: layout.screen.maxX, y: layout.screen.minY), closes: ramp(t, Cue.home + 2.05, 0.4), in: context)
    }

    private func end(_ t: Double, _ context: GraphicsContext) {
        let place = layout.isWide ? CGPoint(x: 706, y: 226) : CGPoint(x: 270, y: 510)
        kit.headline("احكي", size: 108, at: place, t: t, from: Cue.end + 0.38, in: context)
        kit.headline("حمّله مجاني من GitHub", size: 31, at: place.moved(0, 88), t: t, from: Cue.end + 0.6, weight: .semibold, in: context)
        kit.headline(
            "github.com/obadasemary/Ehki", size: 25, at: place.moved(0, 132), t: t, from: Cue.end + 0.95, ink: \.link, tints: false, weight: .semibold,
            isRightToLeft: false, in: context
        )
        kit.label(
            "مفتوح المصدر، للماك بمعالج Apple و\u{200A}macOS 15 أو أحدث", size: 17.5, at: place.moved(0, 170), weight: .semibold,
            opacity: ramp(t, Cue.end + 1.4, 0.35), in: context
        )
    }
}
