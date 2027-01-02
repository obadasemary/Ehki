import EhkiCore
import SwiftUI

@MainActor
@Observable
final class EdgeMarkLook {
    var state = EdgeMarkState.ready
    var edge = ScreenEdge.left
    var isPointedAt = false
}

extension EdgeMarkState {
    func thickness(isPointedAt: Bool) -> CGFloat { isPointedAt ? 32 : self == .ready ? 6 : 18 }
    func length(isPointedAt: Bool) -> CGFloat { self == .ready && !isPointedAt ? 46 : EdgeSpot.longest }

    var spoken: String {
        switch self {
        case .ready: String(localized: "Start dictation")
        case .starting, .listening: String(localized: "Stop and write")
        case .writing: String(localized: "Writing…")
        case let .blocked(block): block.reason
        }
    }
}

extension EdgeMarkState.Block {
    var reason: String {
        switch self {
        case .microphone: String(localized: "Ehki cannot hear you. Allow the microphone.")
        case .accessibility: String(localized: "Ehki cannot notice the key or write for you. Allow Accessibility.")
        case .keyboard: String(localized: "Another app is blocking keyboard shortcuts")
        }
    }
}

struct EdgeMarkView: View {
    let look: EdgeMarkLook
    let level: () -> Float
    @Environment(\.themeColors) private var colors

    var body: some View {
        ZStack {
            shape.fill(Palette.page)
            shape.strokeBorder(.white.opacity(0.5))
            content
        }
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        let inner = min(look.state.thickness(isPointedAt: look.isPointedAt), 16)
        return switch look.edge {
        case .left: UnevenRoundedRectangle(bottomTrailingRadius: inner, topTrailingRadius: inner)
        case .right: UnevenRoundedRectangle(topLeadingRadius: inner, bottomLeadingRadius: inner)
        case .bottom: UnevenRoundedRectangle(topLeadingRadius: inner, topTrailingRadius: inner)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch look.state {
        case .ready where look.isPointedAt: MarkView(form: .small, size: 27)
        case .ready:
            let isSide = look.edge.isSide
            Capsule().fill(.linearGradient(
                stops: [
                    .init(color: Color(hex: colors.arabic), location: 0.3), .init(color: Color(hex: colors.english), location: 0.7),
                ],
                startPoint: isSide ? .top : .trailing, endPoint: isSide ? .bottom : .leading
            ))
            .frame(width: isSide ? 2.5 : 24, height: isSide ? 24 : 2.5)
        case .listening where look.isPointedAt:
            Image(systemName: "stop.fill").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
        case .starting, .listening, .writing, .blocked: EdgeMarkSign(look: look, level: level)
        }
    }
}

private struct EdgeMarkSign: View {
    let look: EdgeMarkLook
    let level: () -> Float
    @Environment(\.themeColors) private var colors

    private var isSide: Bool { look.edge.isSide }
    private var size: CGSize { isSide ? CGSize(width: 18, height: 40) : CGSize(width: 40, height: 18) }

    var body: some View {
        switch look.state {
        case .listening:
            LevelCanvas(level: { Double(level().loudness) }) { [colors, isSide] context, space, level in
                context.translateBy(x: space.width / 2, y: space.height / 2)
                Self.bars(level, colors, isSide: isSide, in: context)
            }
            .frame(width: size.width, height: size.height)
        case .starting, .writing:
            LayerPicture(size: size, key: [colors.arabic, colors.blend, colors.english, isSide ? 1 : 0], motion: look.state == .writing ? .fading : .still) {
                [colors, isSide, size] context in
                context.translateBy(x: size.width / 2, y: size.height / 2)
                for (place, hue) in [(-8.0, colors.arabic), (0, colors.blend), (8, colors.english)] {
                    let middle = Self.spot(place, 0, isSide: isSide)
                    context.setFillColor(MarkInk.color(hue))
                    context.fillEllipse(in: CGRect(x: middle.x - 2.6, y: middle.y - 2.6, width: 5.2, height: 5.2))
                }
            }
            .frame(width: size.width, height: size.height)
        case .blocked, .ready:
            Canvas { [colors] context, space in
                context.withCGContext { context in
                    context.translateBy(x: space.width / 2, y: space.height / 2)
                    context.markBang(MarkInk.color(colors.warning), width: 4.25, scale: isSide || look.isPointedAt ? 0.8 : 0.5)
                }
            }
            .frame(width: size.width, height: isSide ? size.height : look.isPointedAt ? 30 : 18)
        }
    }

    private static func bars(_ level: Double, _ colors: ThemeColors, isSide: Bool, in context: CGContext) {
        let bars: [MarkShape.Bar] = [(-14, 2.5), (-7, 4), (0, 5.2), (7, 3.2), (14, 2.5)]
        let hues = [
            colors.arabic, MarkInk.mix(colors.arabic, colors.blend, 0.6), colors.blend, MarkInk.mix(colors.english, colors.blend, 0.5), colors.english,
        ]
        context.setLineWidth(3.4)
        context.setLineCap(.round)
        for (index, bar) in bars.enumerated() {
            let half = max(0.4, bar.half * LevelFollower.lift(level, index))
            context.setStrokeColor(MarkInk.color(hues[index]))
            context.move(to: spot(bar.x, -half, isSide: isSide))
            context.addLine(to: spot(bar.x, half, isSide: isSide))
            context.strokePath()
        }
    }

    private static func spot(_ along: Double, _ across: Double, isSide: Bool) -> CGPoint {
        isSide ? CGPoint(x: across, y: along) : CGPoint(x: -along, y: across)
    }
}

struct EdgeMarkLabel: View {
    let state: EdgeMarkState
    let keys: String

    var body: some View {
        HStack(spacing: 5) {
            if case let .blocked(block) = state {
                Text(verbatim: block.reason)
            } else {
                Text("Dictate")
                Text(verbatim: keys).fontWeight(.bold)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(Palette.ink)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background(Palette.page, in: .capsule)
        .overlay(Capsule().strokeBorder(.white.opacity(0.5)))
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }
}
