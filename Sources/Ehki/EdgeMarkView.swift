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
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            shape.fill(Palette.background)
            shape.strokeBorder(.white.opacity(0.5))
            content
        }
        .environment(\.colorScheme, .dark)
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
        let isSide = look.edge.isSide
        switch look.state {
        case .ready where look.isPointedAt: symbol("mic.fill", size: 15)
        case .ready: Capsule().fill(Palette.voice).frame(width: isSide ? 2 : 14, height: isSide ? 14 : 2)
        case .listening where look.isPointedAt: symbol("stop.fill", size: 15)
        case .listening: EdgeMarkBars(isSide: isSide, level: level)
        case .starting, .writing:
            symbol("ellipsis", size: look.isPointedAt ? 16 : 13)
                .symbolEffect(.pulse, isActive: !reducesMotion)
                .rotationEffect(.degrees(isSide ? 90 : 0))
        case .blocked: symbol("exclamationmark", size: look.isPointedAt ? 16 : 12)
        }
    }

    private func symbol(_ name: String, size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size, weight: .bold)).foregroundStyle(Palette.voice)
    }
}

private struct EdgeMarkBars: View {
    let isSide: Bool
    let level: () -> Float
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    private static let weights: [Float] = [0.5, 0.8, 1, 0.75, 0.45]

    var body: some View {
        let loudness = level().loudness
        let layout = isSide ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
        layout {
            ForEach(Self.weights.indices, id: \.self) { index in
                let size = 3 + CGFloat(loudness * Self.weights[index]) * 9
                Capsule().fill(Palette.voice).frame(width: isSide ? size : 3, height: isSide ? 3 : size)
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.1), value: loudness)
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
        .background(Palette.background, in: .capsule)
        .overlay(Capsule().strokeBorder(.white.opacity(0.5)))
        .environment(\.colorScheme, .dark)
        .fixedSize()
    }
}
