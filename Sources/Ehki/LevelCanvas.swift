import SwiftUI

final class LevelFollower {
    private(set) var level = 0.0
    private var last: Date?

    func follow(_ goal: Double, at date: Date) -> Double {
        let passed = last.map { min(max(date.timeIntervalSince($0), 0), 0.5) }
        last = date
        level = passed.map { level + (goal - level) * (1 - exp(-$0 / (goal > level ? 0.06 : 0.18))) } ?? goal
        return level
    }

    static func lift(_ level: Double, _ index: Int) -> Double { 0.28 + level * (index.isMultiple(of: 2) ? 1.02 : 0.9) }
}

extension EnvironmentValues {
    @Entry var isWindowVisible = true
}

struct LevelCanvas: View {
    let level: () -> Double
    let draw: (CGContext, CGSize, Double) -> Void
    @State private var follower = LevelFollower()
    @Environment(\.isWindowVisible) private var isVisible
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: reducesMotion ? 0.25 : 1 / 30, paused: !isVisible)) { frame in
            let level = follower.follow(level(), at: frame.date)
            Canvas { context, space in
                context.withCGContext { draw($0, space, level) }
            }
        }
        .accessibilityHidden(true)
    }
}

extension MarkShape {
    static func spoken(_ level: Double) -> [Bar] {
        let tall: [Bar] = [(-16, 4), (-8, 9), (0, 14), (8, 7), (16, 3.5)]
        return tall.enumerated().map { ($1.x, max(1, $1.half * LevelFollower.lift(level, $0))) }
    }
}

extension Float {
    var loudness: Float { Swift.max(0, Swift.min(1, (20 * log10(Swift.max(self, 1e-5)) + 55) / 40)) }
}
