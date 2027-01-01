import AppKit
import EhkiCore
import SwiftUI

@MainActor
final class PillController {
    private unowned let model: AppModel
    private var panel: NSPanel?
    private var hiding: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        withObservationTracking {
            update(for: model.session.phase)
        } onChange: { [weak self] in
            Task { @MainActor in self?.start() }
        }
    }

    private func update(for phase: DictationSession.Phase) {
        hiding?.cancel()
        switch phase {
        case .idle where model.isHinting: show(near: nil)
        case .idle: hide(after: .zero)
        case .starting, .listening, .working: show(near: model.session.currentPlace.spot)
        case let .finished(outcome):
            show(near: model.session.currentPlace.spot)
            hide(after: max(Self.time(for: outcome), model.session.translationProblem == nil ? .zero : .seconds(6)))
        }
    }

    private static func time(for outcome: DictationSession.Outcome) -> Duration {
        switch outcome {
        case .written(.inserted, usedBackup: false): .seconds(0.9)
        case .written(.inserted, usedBackup: true): .seconds(3)
        case .written(.pasted, _): .seconds(4)
        case .written(.refused, _), .written(.unconfirmed, _): .seconds(15)
        case .noSpeech: .seconds(1.8)
        case .microphoneFailed: .seconds(5)
        case .cancelled: .seconds(5)
        case .listenerFailed: .seconds(10)
        }
    }

    private func show(near spot: TypingSpot?) {
        let panel = panel ?? makePanel()
        self.panel = panel
        let height = NSScreen.screens.first?.frame.height ?? 0
        let spot = spot.map { spot in
            TypingSpot(
                caret: spot.caret.map { PillSpot.flipped($0, screenHeight: height) }, field: spot.field.map { PillSpot.flipped($0, screenHeight: height) },
                window: spot.window.map { PillSpot.flipped($0, screenHeight: height) }
            )
        }
        let point = (spot?.caret ?? spot?.field ?? spot?.window).map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            panel.setFrame(PillSpot.frame(size: CGSize(width: 420, height: 64), near: spot, in: area), display: true)
        }
        panel.orderFrontRegardless()
    }

    private func hide(after delay: Duration) {
        hiding = Task {
            try? await Task.sleep(for: delay)
            while model.isPressIgnored, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled else { return }
            panel?.orderOut(nil)
            model.session.dismiss()
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = FirstClickView(rootView: PillView(model: model).followsAppLanguage())
        return panel
    }
}

final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
}

struct PillView: View {
    let model: AppModel
    var sample: DictationSession.Phase?
    var sampleProblem: TranslationProblem?

    private var phase: DictationSession.Phase { sample ?? model.session.phase }

    var body: some View {
        HStack(spacing: 10) {
            switch phase {
            case .idle:
                if model.isHinting {
                    Image(systemName: "hand.tap").foregroundStyle(Palette.voice)
                    Text("Keep holding while you speak, or press twice")
                }
            case .starting:
                ProgressView().controlSize(.small)
            case .listening:
                Circle().fill(.red).frame(width: 8, height: 8)
                if model.isKeyboardBlocked {
                    Text("Another app blocks the keyboard")
                } else {
                    LevelBars(level: model.level).foregroundStyle(Palette.voice)
                    target
                    if model.session.willTranslate { Text("In English").foregroundStyle(.secondary) }
                    if let start = model.startedAt {
                        Text(start, style: .timer).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                if model.session.isHandsFree || model.isKeyboardBlocked {
                    Button("Cancel") { model.cancel() }.controlSize(.small)
                    Button("Finish") { model.toggleFromMenu() }.controlSize(.small)
                }
            case .working:
                if model.isPressIgnored {
                    notListening
                    Text("Not listening. Still writing the last one…")
                } else {
                    ProgressView().controlSize(.small)
                    if model.session.isTranslating {
                        Text("\(model.translation.namedInPill) is translating…")
                    } else {
                        Text(model.session.isListenerLoading ? "\(model.session.listener.name) is still loading…" : "Writing…")
                    }
                }
            case let .finished(outcome):
                if model.isPressIgnored {
                    notListening
                    Text("Not listening")
                    if case .written(.inserted, _) = outcome, model.session.translationProblem == nil {} else { result(outcome) }
                } else {
                    result(outcome)
                }
            }
        }
        .font(.system(size: 13, weight: .medium))
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(.regularMaterial, in: .capsule)
        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
        .opacity(phase == .idle && !model.isHinting ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func result(_ outcome: DictationSession.Outcome) -> some View {
        switch (outcome, sampleProblem ?? model.session.translationProblem) {
        case let (.written(insertion, _), problem?):
            TranslationResult(model: model, problem: problem, wasWritten: [.inserted, .pasted].contains(insertion))
            if insertion == .pasted ? problem != .overLimit : insertion != .inserted { copyButton }
        default: plainResult(outcome)
        }
    }

    @ViewBuilder
    private func plainResult(_ outcome: DictationSession.Outcome) -> some View {
        switch outcome {
        case let .written(.inserted, usedBackup):
            Image(systemName: "checkmark").foregroundStyle(.green).accessibilityLabel("Done")
            if usedBackup { Text("\(model.session.listener.name) did not answer, so TinyASR wrote this") }
        case let .written(.pasted, usedBackup):
            Image(systemName: "checkmark").foregroundStyle(.green)
            Text(usedBackup ? "Pasted, using TinyASR" : "Pasted")
            copyButton
        case .written(.refused, _), .written(.unconfirmed, _):
            Image(systemName: "doc.on.clipboard")
            Text("Not written. Your text is ready")
            copyButton
        case .noSpeech:
            Image(systemName: "waveform.slash")
            Text("No speech heard")
        case .microphoneFailed:
            Image(systemName: "mic.slash.fill").foregroundStyle(.red)
            Text("The microphone did not start")
        case .listenerFailed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            Text("Could not turn this into text")
            Button("Retry") { model.session.retry() }.controlSize(.small)
        case .cancelled:
            Text("Cancelled")
            Button("Undo") { model.session.undo() }.controlSize(.small)
        }
    }

    @ViewBuilder
    private var target: some View {
        let place = model.session.currentPlace
        if !place.takesText {
            Text("Click where you want to write")
        } else if let name = place.appName {
            if let id = place.appBundleID, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 16, height: 16).accessibilityHidden(true)
            }
            Text(verbatim: name)
        }
    }

    private var notListening: some View {
        Image(systemName: "mic.slash.fill").foregroundStyle(.orange).accessibilityHidden(true)
    }

    private var copyButton: some View {
        Button("Copy") {
            model.copyLast()
            model.session.dismiss()
        }
        .controlSize(.small)
    }
}

private struct LevelBars: View {
    let level: Float
    private static let weights: [Float] = [0.5, 0.8, 1, 0.75, 0.45]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Self.weights.indices, id: \.self) { index in
                Capsule().frame(width: 3, height: height(Self.weights[index]))
            }
        }
        .frame(height: 20)
        .animation(.easeOut(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }

    private func height(_ weight: Float) -> CGFloat {
        4 + CGFloat(level.loudness * weight) * 16
    }
}
