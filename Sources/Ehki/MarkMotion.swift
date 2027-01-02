import EhkiCore
import SwiftUI

enum MarkState: Equatable {
    case starting
    case recording
    case thinking
    case translating
    case done
    case problem
    case nothing

    var isTurning: Bool { self == .thinking || self == .translating }
}

struct PillMark: View {
    struct Still {
        var loudness = 0.0
        var turn = 0.0
    }

    let state: MarkState
    var still: Still?
    let loudness: () -> Double
    @State private var sign: MarkState
    @Environment(\.themeColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    init(state: MarkState, still: Still? = nil, loudness: @escaping () -> Double) {
        self.state = state
        self.still = still
        self.loudness = loudness
        _sign = State(initialValue: state)
    }

    var body: some View {
        ZStack {
            LayerPicture(size: CGSize(width: 36, height: 36), key: ink, motion: motion) { [ink] context in
                context.fitMark(in: CGSize(width: 36, height: 36), reach: 46)
                context.markSolid(ink, hole: (33, 21.5, 21), grow: 1)
            }
            if sign == .recording {
                LevelCanvas(level: { still?.loudness ?? loudness() }) { [colors] context, space, level in
                    context.fitMark(in: space, reach: 46)
                    context.markBars(MarkShape.spoken(level), width: 5, color: MarkInk.color(colors.voice))
                }
            } else {
                Canvas { context, space in
                    context.withCGContext { context in
                        context.fitMark(in: space, reach: 46)
                        Self.draw(sign, colors, in: context)
                    }
                }
            }
        }
        .frame(width: 36, height: 36)
        .task(id: state) {
            if sign.isTurning, !state.isTurning, !reducesMotion { try? await Task.sleep(for: .seconds(LayerPictureView.returnTime)) }
            if !Task.isCancelled { sign = state }
        }
        .accessibilityHidden(true)
    }

    private var motion: LayerMotion {
        if let still { .turned(still.turn) } else if state.isTurning { reducesMotion ? .fading : .turning } else { .still }
    }

    private var ink: MarkInk {
        switch state {
        case .translating: MarkInk(english: colors.english, blend: colors.english, arabic: colors.blend, voice: colors.voice, isSharp: true)
        case .problem, .nothing: colors.greyMark.sharp
        default: colors.mark.sharp
        }
    }

    static func draw(_ sign: MarkState, _ colors: ThemeColors, in context: CGContext) {
        let voice = MarkInk.color(colors.voice)
        switch sign {
        case .done:
            context.setStrokeColor(voice)
            context.setLineWidth(6)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addLines(between: [CGPoint(x: -10, y: 1), CGPoint(x: -3, y: 8), CGPoint(x: 11, y: -7)])
            context.strokePath()
        case .problem: context.markBang(MarkInk.color(colors.warning), width: 6.5)
        default:
            context.setFillColor(voice)
            for x in [-10.0, 0, 10] { context.fillEllipse(in: CGRect(x: x - 3.4, y: -3.4, width: 6.8, height: 6.8)) }
        }
    }
}
