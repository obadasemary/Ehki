import EhkiCore
import SwiftUI

struct IntroView: View {
    let keys: IntroKeys
    let edge: ScreenEdge?
    let isReplaying: Bool
    let clock: IntroClock
    let close: () -> Void
    private let texts = IntroTexts()
    @State private var scene: IntroScene
    @State private var step: Int?
    @State private var mark = EdgeMarkLook()
    @State private var isResting: Bool
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.isWindowVisible) private var isVisible
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.layoutDirection) private var direction
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(
        keys: [SpeakingKeys], edge: ScreenEdge?, isReplaying: Bool = false, scene: IntroScene = .cursor, clock: IntroClock = IntroClock(),
        close: @escaping () -> Void
    ) {
        self.keys = IntroKeys(keys)
        self.edge = edge
        self.isReplaying = isReplaying
        self.clock = clock
        self.close = close
        _scene = State(initialValue: scene)
        _isResting = State(initialValue: clock.isHeld)
    }

    private var isRightToLeft: Bool { direction == .rightToLeft }
    private var isStill: Bool { reducesMotion || isResting }
    private var isMoving: Bool { isVisible && !isStill }
    private var stage: IntroStage {
        IntroStage(
            scene: scene, keys: keys, texts: texts, isRightToLeft: isRightToLeft, theme: theme, scheme: scheme, isSharp: contrast == .increased
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                let isNarrow = space.size.width < 640
                VStack(spacing: 0) {
                    picture.frame(height: min(space.size.height * (isNarrow ? 0.46 : 0.64), space.size.width * 0.44))
                    ViewThatFits(in: .vertical) {
                        words(isNarrow: isNarrow)
                        ScrollView { words(isNarrow: isNarrow) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Palette.line.frame(height: 1)
            controls
        }
        .background { shortcuts }
        .onChange(of: isMoving, initial: true) { clock.run(isMoving) }
    }

    private var picture: some View {
        let stage = stage
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving)) { timeline in
            let time = clock.heldTime ?? (isStill ? scene.still : clock.time(at: timeline.date))
            Canvas { context, size in
                clock.count()
                stage.draw(in: context, size: size, time: time)
            }
            .onChange(of: scene.step(at: time), initial: true) { _, now in step = now }
            .onChange(of: stage.edgeMark(at: time), initial: true) { _, now in mark.state = now }
            .onChange(of: time >= scene.playTime) { _, isOver in if isOver { isResting = true } }
        }
        .id(scene)
        .background(Palette.rail)
        .overlay(alignment: markPlace) { edgeMark }
        .overlay(alignment: .top) { Palette.line.frame(height: 1) }
        .overlay(alignment: .bottom) { Palette.line.frame(height: 1) }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: texts.picture(scene, story: stage.story)))
        .accessibilityAddTraits(.isImage)
    }

    private var markPlace: Alignment {
        switch edge {
        case .right: isRightToLeft ? .leading : .trailing
        case .bottom: .bottom
        case .left, nil: isRightToLeft ? .trailing : .leading
        }
    }

    @ViewBuilder
    private var edgeMark: some View {
        if scene == .keys, let edge {
            let long = mark.state.length(isPointedAt: false)
            let thick = mark.state.thickness(isPointedAt: false)
            EdgeMarkView(look: mark) { [clock] in clock.loudness }
                .environment(\.colorScheme, .dark)
                .frame(width: edge.isSide ? thick : long, height: edge.isSide ? long : thick)
                .onAppear { mark.edge = edge }
        }
    }

    private func words(isNarrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: isNarrow ? 5 : 10) {
            Text(verbatim: texts.title(scene, style: keys.style))
                .font(.system(size: isNarrow ? 20 : 27, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isTitleFocused)
            let steps = texts.steps(scene, style: keys.style, keys: keys.title)
            if !steps.isEmpty {
                let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                layout {
                    ForEach(steps.indices, id: \.self) { index in
                        IntroStep(number: index, text: steps[index], size: isNarrow ? 12.5 : 13.5, now: isStill && !clock.isHeld ? steps.count : step ?? -1)
                    }
                }
            }
            Text(verbatim: texts.detail(scene))
                .font(.system(size: steps.isEmpty ? 15 : isNarrow ? 11.5 : 12.5))
                .foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 740, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, isNarrow ? 20 : 28)
        .padding(.vertical, isNarrow ? 8 : 18)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if let previous = scene.previous {
                Button { go(previous) } label: { Text(verbatim: texts.find("Back")) }.buttonStyle(.ehki)
            }
            dots
            Spacer(minLength: 4)
            if scene.next != nil { Button(action: close) { Text(verbatim: texts.find("Skip")) }.buttonStyle(.ehki) }
            Button { go(scene.next) } label: {
                if scene.next != nil { Text(verbatim: texts.find("Next")) } else if isReplaying { Text("Done") } else { Text("Continue") }
            }
            .buttonStyle(.ehkiMain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 13)
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(IntroScene.allCases) { item in
                Button { go(item) } label: {
                    Capsule().fill(item == scene ? Palette.accent : Palette.line)
                        .frame(width: item == scene ? 18 : 8, height: 8)
                        .padding(.horizontal, 4)
                        .frame(height: 32)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(item.rawValue + 1)/\(IntroScene.allCases.count)"))
                .accessibilityHint(Text(verbatim: texts.title(item, style: keys.style)))
                .accessibilityAddTraits(item == scene ? .isSelected : [])
            }
        }
        .fixedSize()
    }

    private var shortcuts: some View {
        Group {
            Button("") { turn(isRightToLeft ? scene.next : scene.previous) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { turn(isRightToLeft ? scene.previous : scene.next) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("", action: close).keyboardShortcut(.cancelAction)
        }
        .buttonStyle(.plain)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func turn(_ scene: IntroScene?) {
        if let scene { go(scene) }
    }

    private func go(_ next: IntroScene?) {
        guard let next else { return close() }
        guard next != scene else { return }
        clock.restart()
        isResting = clock.isHeld
        step = nil
        scene = next
        isTitleFocused = true
    }
}

@MainActor
@Observable
final class IntroClock {
    var heldTime: Double?
    @ObservationIgnored private var start: Date?
    @ObservationIgnored private var played = 0.0
    @ObservationIgnored private(set) var frames = 0

    init(heldAt time: Double? = nil) { heldTime = time }

    var isHeld: Bool { heldTime != nil }
    var loudness: Float { Float(0.02 + 0.1 * abs(sin(time(at: .now) * 8.3) * cos(time(at: .now) * 2.7))) }

    func time(at date: Date) -> Double { played + (start.map { max(0, date.timeIntervalSince($0)) } ?? 0) }

    func run(_ runs: Bool) {
        if runs { start = start ?? .now } else {
            played = time(at: .now)
            start = nil
        }
    }

    func restart() {
        played = 0
        if start != nil { start = .now }
    }

    func count() { frames += 1 }
}

private struct IntroStep: View {
    let number: Int
    let text: String
    let size: Double
    let now: Int

    private var isNow: Bool { number == now }
    private var isDone: Bool { number < now }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                if isDone {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.card)
                } else {
                    Text(verbatim: "\(number + 1)").font(.system(size: 11, weight: .semibold))
                }
            }
            .frame(width: size + 6.5, height: size + 6.5)
            .background(isDone ? Palette.accent : .clear, in: .circle)
            .overlay(Circle().strokeBorder(isDone ? .clear : isNow ? Palette.ink : Palette.line, lineWidth: isNow ? 1.5 : 1))
            Text(verbatim: text)
                .font(.system(size: size, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(isNow || isDone ? Palette.ink : Palette.dim)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(number + 1). \(text)"))
    }
}
