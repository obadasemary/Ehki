import SwiftUI

struct QandeelModel {
    struct Bell { let wide, tall, lift: Double }
    struct Braids { let count, strands: Int, width, length, turns, spread: Double }
    struct Threads { let most, least, gap, length, weight, opacity: Double }

    let bell: Bell
    let braids: Braids
    let threads: Threads
    let sway, lag: Double

    static let nabra = QandeelModel(
        bell: Bell(wide: 1.1, tall: 1, lift: 0.1),
        braids: Braids(count: 3, strands: 5, width: 0.11, length: 1.15, turns: 9, spread: 0.5),
        threads: Threads(most: 12, least: 4, gap: 9, length: 0.95, weight: 0.85, opacity: 0.7), sway: 1, lag: 1
    )
}

struct QandeelPose: Equatable {
    enum Channel: Int, CaseIterable {
        case across, down, tilt, squash, puff, flare, fan, leftArm, rightArm, spin, shiver, still, trip, stretch, x, y
    }

    private(set) var values = SIMD16<Double>.zero

    subscript(channel: Channel) -> Double {
        get { values[channel.rawValue] }
        set { values[channel.rawValue] = newValue }
    }

    var center: CGPoint {
        get { CGPoint(x: self[.x], y: self[.y]) }
        set { (self[.x], self[.y]) = (newValue.x, newValue.y) }
    }

    var mirrored: QandeelPose {
        var pose = self
        for channel in [Channel.across, .tilt, .spin] { pose[channel] = -self[channel] }
        (pose[.leftArm], pose[.rightArm]) = (self[.rightArm], self[.leftArm])
        return pose
    }

    static func settled(_ before: QandeelPose, _ now: QandeelPose, _ after: QandeelPose, _ amount: Double) -> QandeelPose {
        var sum = now.values
        for pose in [before, after] {
            var near = pose
            let apart = pose[.spin] - now[.spin]
            near[.spin] = now[.spin] + apart - 2 * .pi * (apart / 2 / .pi).rounded()
            sum += near.values
        }
        var pose = now
        pose.values += (sum / 3 - now.values) * amount
        return pose
    }
}

struct QandeelMovement {
    enum Ease { case both, start, end, sharp }

    struct Key {
        let time, value: Double
        let ease: Ease

        init(_ time: Double, _ value: Double, _ ease: Ease = .both) {
            (self.time, self.value, self.ease) = (time, value, ease)
        }
    }

    let length: Double
    private let tracks: [(channel: QandeelPose.Channel, keys: [Key])]

    init(length: Double, tracks: KeyValuePairs<QandeelPose.Channel, [Key]>) {
        self.length = length
        self.tracks = tracks.map { ($0.key, $0.value) }
    }

    func pose(at time: Double) -> QandeelPose {
        var pose = QandeelPose()
        let time = min(max(time, 0), length)
        for track in tracks { pose[track.channel] = Self.value(track.keys, at: time) }
        return pose
    }

    private static func value(_ keys: [Key], at time: Double) -> Double {
        let next = min(max(1, keys.firstIndex { $0.time >= time } ?? keys.count), keys.count - 1)
        let (from, to) = (keys[next - 1], keys[next])
        let part = min(1, max(0, (time - from.time) / (to.time - from.time)))
        let eased: Double = switch to.ease {
        case .both: part.eased
        case .start: part * part
        case .end: 1 - (1 - part) * (1 - part)
        case .sharp: part < 0.5 ? 8 * pow(part, 4) : 1 - 8 * pow(1 - part, 4)
        }
        return from.value + (to.value - from.value) * eased
    }
}

struct QandeelBell {
    static let unit = 44.0

    let pose: QandeelPose
    let radius, phase, wake: Double
    let lift: Double
    let swell: Double
    private let wide, tall, cosine, sine, shake: Double
    private let edge: [(x: Double, y: Double, angle: Double)]

    init(_ model: QandeelModel, _ pose: QandeelPose, radius: Double, phase: Double, wake: Double) {
        self.pose = pose
        self.radius = radius
        self.phase = phase
        self.wake = wake
        let breath = 0.06 * sin(phase * 2) * (1 - pose[.still]) * (1 - abs(pose[.squash]) * 0.5)
        let press = (pose[.squash] + breath) * wake
        wide = 1.0.mixed(with: model.bell.wide, wake) * (1 + 0.2 * press + pose[.puff])
        tall = 1.0.mixed(with: model.bell.tall, wake) * (1 - 0.2 * press + pose[.puff] * 0.8)
        lift = model.bell.lift * wake
        swell = 1 + 0.12 * sin(phase * 2) * (1 - wake)
        cosine = cos(pose[.tilt])
        sine = sin(pose[.tilt])
        shake = pose[.shiver] * sin(phase * 26) * 0.035
        let (turn, swell) = (6 * sin(phase) * wake * .pi / 180 + pose[.spin] / 2, swell)
        edge = (0...14).map { index in
            let loop = MarkShape.loop(Double(index) / 14, swell: swell)
            return (loop.rx / Self.unit, loop.ry / Self.unit, loop.degrees * .pi / 180 + turn)
        }
    }

    func place(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: pose[.x] + radius * (x * cosine - y * sine + shake), y: pose[.y] + radius * (x * sine + y * cosine))
    }

    func loop(_ part: Double) -> Path {
        let loop = MarkShape.loop(part, swell: swell)
        let turn = loop.degrees * .pi / 180 + 6 * sin(phase) * wake * .pi / 180 + pose[.spin] / 2
        let (rx, ry) = (loop.rx / Self.unit, loop.ry / Self.unit)
        let round = CGAffineTransform(a: cos(turn) * rx * wide, b: sin(turn) * rx * tall, c: -sin(turn) * ry * wide, d: cos(turn) * ry * tall, tx: 0, ty: -lift)
        return Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)).applying(round.concatenating(placing))
    }

    func bar(_ x: Double, _ half: Double) -> (top: CGPoint, bottom: CGPoint) {
        let (x, half) = (x / Self.unit, half / Self.unit)
        return (place(x * wide, -half * tall - lift), place(x * wide, half * tall - lift))
    }

    func root(_ around: Double) -> CGPoint {
        let angle = .pi / 2 - 0.95 * sin(around)
        let reach = edge.reduce(0) { max($0, 1 / hypot(cos(angle - $1.angle) / $1.x, sin(angle - $1.angle) / $1.y)) }
        let out = reach * 0.97 * (1 + 0.1 * pose[.flare])
        return place(out * cos(angle) * wide, out * sin(angle) * tall - lift)
    }

    private var placing: CGAffineTransform {
        CGAffineTransform(
            a: radius * cosine, b: radius * sine, c: -radius * sine, d: radius * cosine, tx: pose[.x] + radius * shake, ty: pose[.y]
        )
    }
}

struct Qandeel {
    static let leastSize = 38.0
    private static let steps = 14

    let model: QandeelModel
    let radius: Double
    let phase: Double
    let wake: Double
    let sharpness: Double
    let bell: QandeelBell
    private let past: [QandeelBell]

    init(
        model: QandeelModel = .nabra, radius: Double, time: Double, wake: Double = 1, sharpness: Double = 1, body: (Double) -> QandeelPose
    ) {
        self.model = model
        self.radius = radius
        self.wake = wake
        self.sharpness = sharpness
        let phase = time * 2 * .pi / 3.6
        self.phase = phase
        let now = body(time)
        bell = QandeelBell(model, now, radius: radius, phase: phase, wake: wake)
        past = (0...Self.steps).map { step in
            let part = Double(step) / Double(Self.steps)
            let moment = time - 0.3 * model.lag * part
            var pose = body(moment)
            if step > 0 { pose = .settled(body(moment - 0.045), pose, body(moment + 0.045), min(1, part * 4)) }
            let away = CGPoint(x: pose[.x] - now[.x], y: pose[.y] - now[.y])
            let pull = 1 / (1 + hypot(away.x, away.y) / (1.1 * radius))
            pose.center = CGPoint(x: now[.x] + away.x * pull, y: now[.y] + away.y * pull)
            return QandeelBell(model, pose, radius: radius, phase: phase, wake: wake)
        }
    }

    var isMark: Bool { 2 * radius * sharpness < Self.leastSize }

    private var shown: Double { radius * sharpness }
    private var skips: Int { shown > 80 ? 1 : shown > 27 ? 2 : 4 }
    private var width: Double { (skips == 1 ? 1.1 + 0.008 * shown : skips == 2 ? 1.75 : 2.1).kept(1.5, 2.8) / sharpness }

    func draw(in context: GraphicsContext, colors: ThemeColors, loudness: Double? = 0) {
        if isMark || wake < 1 {
            var still = context
            if !isMark { still.opacity *= min(1, 2 - 2 * wake) }
            mark(in: still, colors, shows: loudness != nil && (isMark || wake == 0))
        }
        guard !isMark, wake > 0 else { return }
        let whole = context
        var context = context
        context.opacity *= min(1, wake * 2)
        let pose = bell.pose
        let (c, s, far) = (cos(pose[.tilt]), sin(pose[.tilt]), radius * 0.95)
        let slant = CGPoint(x: far * c + 0.3 * far * s, y: far * s - 0.3 * far * c)
        let ink = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [colors.english, colors.blend, colors.arabic].map { Color(hex: $0) }),
            startPoint: CGPoint(x: pose[.x] - slant.x, y: pose[.y] - slant.y), endPoint: CGPoint(x: pose[.x] + slant.x, y: pose[.y] + slant.y)
        )
        context.stroke(braids, with: ink, style: .round(width * 0.92))
        var soft = context
        soft.opacity *= model.threads.opacity
        soft.stroke(threads, with: ink, style: .round(width * model.threads.weight))
        var lines = Path()
        for index in stride(from: 0, through: 28, by: skips) { lines.addPath(bell.loop(Double(index) / 28)) }
        context.stroke(lines, with: ink, style: .round(width))
        if let loudness {
            let bars = Path { path in
                for (index, bar) in MarkShape.fiveBars.enumerated() {
                    let lively = 0.42 + loudness * (index.isMultiple(of: 2) ? 0.78 : 0.7)
                    let (top, bottom) = bell.bar(bar.x, max(0.8, bar.half * 1.0.mixed(with: lively, wake)))
                    path.move(to: top)
                    path.addLine(to: bottom)
                }
            }
            whole.stroke(bars, with: .color(Color(hex: colors.voice)), style: .round(3.9 / QandeelBell.unit * radius))
        }
    }

    private func mark(in context: GraphicsContext, _ colors: ThemeColors, shows bars: Bool) {
        let form: MarkForm = shown < 12 ? .small : shown < 32 ? .middle : .large
        context.withCGContext { context in
            context.translateBy(x: bell.pose[.x], y: bell.pose[.y])
            context.rotate(by: bell.pose[.tilt])
            context.scaleBy(x: radius / QandeelBell.unit, y: radius / QandeelBell.unit)
            form.draw(colors.mark, in: context, bars: bars ? nil : [], swell: bell.swell)
        }
    }

    private var threads: Path {
        let threads = model.threads
        let count = Int((shown / threads.gap).kept(threads.least, threads.most).rounded())
        var path = Path()
        for index in 0..<count {
            let around = (Double(index) + 0.5) / Double(count) * 2 * .pi
            path.addSmooth(hanging(around, long: threads.length * (1 + 0.22 * cos(around * 5 + 1)), turnsWithBell: true))
        }
        return path
    }

    var braids: Path {
        let braids = model.braids
        let strands = Int((shown / 13).kept(Double(min(4, braids.strands)), Double(braids.strands)).rounded())
        let steps = 30
        var path = Path()
        for index in 0..<braids.count {
            let side = -1 + 2 * Double(index) / Double(braids.count - 1)
            let arm: QandeelPose.Channel? = index == 0 ? .leftArm : index == braids.count - 1 ? .rightArm : nil
            let around = asin((side * braids.spread * 1.25).kept(-0.99, 0.99))
            let spine = hanging(around, long: braids.length * (1 + 0.06 * Double(index * 2 % 3)), arm: arm, offset: Double(index))
            let places = (0...steps).map { step in
                let part = Double(step) / Double(steps)
                let (before, after) = (spine.smooth(max(0, part - 0.02)), spine.smooth(min(1, part + 0.02)))
                let long = max(0.001, hypot(after.x - before.x, after.y - before.y))
                return (part, spine.smooth(part), CGPoint(x: -(after.y - before.y) / long, y: (after.x - before.x) / long))
            }
            for strand in 0..<strands {
                let turn = Double(strand) * .pi / Double(strands) + Double(index) * 1.3 - phase * 2
                path.addSmooth(places.map { part, place, across in
                    let wide = braids.width * radius * wake * (0.35 + 2.4 * part - 2.7 * part * part) * sin(part * braids.turns + turn)
                    return place.moved(across.x * wide, across.y * wide)
                })
            }
        }
        return path
    }

    private func hanging(
        _ around: Double, long: Double, arm: QandeelPose.Channel? = nil, offset: Double = 0, turnsWithBell: Bool = false
    ) -> [CGPoint] {
        var (x, y) = (0.0, 0.0)
        return past.enumerated().map { step, bell in
            let part = Double(step) / Double(Self.steps)
            let pose = bell.pose
            let turned = around + (turnsWithBell ? pose[.spin] : 0.45 * sin(pose[.spin]))
            let side = sin(turned)
            let up = arm.map { pose[$0] } ?? 0
            let raised = min(1, up)
            let sign = arm == .rightArm ? 1.0 : -1.0
            let base = bell.root(arm == nil ? turned : turned + sign * 0.5 * raised)
            guard step > 0 else { return base }
            var angle = 0.16 * side + pose[.fan] * side * 0.95 * (1 - 0.35 * part)
            angle += (1 - pose[.still]) * model.sway * 0.55 * (part + 0.15) * (1 - 0.5 * raised) * sin(phase * 2 - part * 4.2 + around * 1.3 + offset)
            if arm != nil {
                let reach = raised * 1.6 * (part * 3).kept(0, 1).eased + max(0, up - 1) * 2.5 * ((part - 0.35) / 0.6).kept(0, 1).eased
                angle += (side / max(0.35, abs(sin(around)))).kept(-1, 1) * reach
            }
            angle += pose[.shiver] * 0.5 * sin(phase * 26 + part * 9 + around * 5) * part
            angle -= pose[.tilt] * (1 - 0.65 * part) * (1 - 0.8 * raised)
            let length = long * (1 + pose[.stretch] * (1 - 0.8 * raised)) * (1 + 0.3 * raised) * wake * radius / Double(Self.steps)
            x += sin(angle) * length
            y += cos(angle) * length
            return base.moved(x, y)
        }
    }
}

extension Double {
    var eased: Double { self * self * (3 - 2 * self) }
    func kept(_ least: Double, _ most: Double) -> Double { Swift.min(most, Swift.max(least, self)) }
    func mixed(with other: Double, _ amount: Double) -> Double { self + (other - self) * amount }
}

extension CGFloat {
    func mixed(with other: CGFloat, _ amount: Double) -> CGFloat { self + (other - self) * CGFloat(amount) }
}

extension CGPoint {
    func moved(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: self.x + x, y: self.y + y) }
    func mixed(with other: CGPoint, _ amount: Double) -> CGPoint {
        CGPoint(x: x.mixed(with: other.x, amount), y: y.mixed(with: other.y, amount))
    }
}

extension StrokeStyle {
    static func round(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
}

extension Path {
    mutating func addSmooth(_ points: [CGPoint]) {
        guard let first = points.first else { return }
        move(to: first)
        for index in points.indices.dropFirst() {
            let (from, to) = (points[index - 1], points[index])
            let (before, after) = (points[max(0, index - 2)], points[min(points.count - 1, index + 1)])
            addCurve(
                to: to, control1: from.moved((to.x - before.x) / 6, (to.y - before.y) / 6), control2: to.moved((from.x - after.x) / 6, (from.y - after.y) / 6)
            )
        }
    }
}

extension [CGPoint] {
    func smooth(_ part: Double) -> CGPoint {
        let place = part.kept(0, 1) * Double(count - 1)
        let index = Swift.min(Int(place), count - 2)
        let t = place - Double(index)
        let (a, b, c, d) = (self[Swift.max(0, index - 1)], self[index], self[index + 1], self[Swift.min(count - 1, index + 2)])
        func value(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)))
        }
        return CGPoint(x: value(a.x, b.x, c.x, d.x), y: value(a.y, b.y, c.y, d.y))
    }
}
