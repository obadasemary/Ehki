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
            panel.setFrame(PillSpot.frame(size: PillView.space, near: spot, in: area), display: true)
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
        panel.contentView = FirstClickView(rootView: PillView(model: model).followsAppLanguage().themed(model.settings))
        return panel
    }
}

final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
}

struct PillView: View {
    static let space = CGSize(width: 580, height: 80)

    let model: AppModel
    var sample: DictationSession.Phase?
    var sampleProblem: TranslationProblem?
    var sampleMark: PillMark.Still?

    private var phase: DictationSession.Phase { sample ?? model.session.phase }
    private var problem: TranslationProblem? { sampleProblem ?? model.session.translationProblem }

    var body: some View {
        let isShown = phase != .idle || model.isHinting
        HStack(spacing: 11) {
            if isShown {
                PillMark(state: mark, still: sampleMark) { [model] in Double(model.level.loudness) }.padding(.trailing, -1)
            }
            words
        }
        .buttonStyle(.ehkiRound)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Palette.ink)
        .lineLimit(1)
        .padding(.leading, 7)
        .padding(.trailing, phase == .starting ? 8 : hasButton ? 11 : 17)
        .frame(height: 50)
        .background { Capsule().fill(Palette.card).shadow(color: .black.opacity(0.28), radius: 7, y: 4) }
        .overlay(Capsule().strokeBorder(Palette.ink.faded(0.22)))
        .opacity(isShown ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mark: MarkState {
        switch phase {
        case .idle, .starting: .starting
        case .listening: .recording
        case .working: model.isPressIgnored ? .problem : model.session.isTranslating ? .translating : .thinking
        case let .finished(outcome): model.isPressIgnored ? .problem : Self.mark(outcome, hasProblem: problem != nil)
        }
    }

    private static func mark(_ outcome: DictationSession.Outcome, hasProblem: Bool) -> MarkState {
        switch outcome {
        case .written(.inserted, _), .written(.pasted, _): hasProblem ? .problem : .done
        case .written, .microphoneFailed, .listenerFailed: .problem
        case .noSpeech, .cancelled: .nothing
        }
    }

    private var hasButton: Bool {
        switch phase {
        case .idle, .starting, .working: false
        case .listening: model.session.isHandsFree || model.isKeyboardBlocked
        case .finished(.written(.inserted, _)): problem == .overLimit
        case let .finished(outcome): ![.noSpeech, .microphoneFailed].contains(outcome)
        }
    }

    @ViewBuilder
    private var words: some View {
        switch phase {
        case .idle:
            if model.isHinting { Text("Keep holding while you speak, or press twice") }
        case .starting: EmptyView()
        case .listening:
            if model.isKeyboardBlocked {
                Text("Another app blocks the keyboard")
            } else {
                target
                if model.session.willTranslate { Text("In English").foregroundStyle(Palette.dim) }
                if let start = model.startedAt {
                    Text(start, style: .timer).monospacedDigit().foregroundStyle(Palette.dim)
                }
            }
            if model.session.isHandsFree || model.isKeyboardBlocked {
                Button("Cancel") { model.cancel() }
                Button("Finish") { model.toggleFromMenu() }.buttonStyle(.ehkiRoundMain)
            }
        case .working:
            if model.isPressIgnored {
                Text("Not listening. Still writing the last one…")
            } else if model.session.isTranslating {
                Text("\(model.translation.namedInPill) is translating…")
            } else {
                Text(model.session.isListenerLoading ? "\(model.session.listener.name) is still loading…" : "Writing…")
            }
        case let .finished(outcome):
            if model.isPressIgnored {
                Text("Not listening")
                if case .written(.inserted, _) = outcome, problem == nil {} else { result(outcome) }
            } else {
                result(outcome)
            }
        }
    }

    @ViewBuilder
    private func result(_ outcome: DictationSession.Outcome) -> some View {
        switch (outcome, problem) {
        case let (.written(insertion, _), problem?):
            TranslationResult(model: model, problem: problem, wasWritten: [.inserted, .pasted].contains(insertion))
            if insertion == .pasted ? problem != .overLimit : insertion != .inserted { copyButton(isMain: insertion != .pasted) }
        default: plainResult(outcome)
        }
    }

    @ViewBuilder
    private func plainResult(_ outcome: DictationSession.Outcome) -> some View {
        switch outcome {
        case let .written(.inserted, usedBackup):
            if usedBackup {
                Text("\(model.session.listener.name) did not answer, so TinyASR wrote this")
            } else {
                Text("Done").fontWeight(.semibold).foregroundStyle(Palette.good)
            }
        case let .written(.pasted, usedBackup):
            Text(usedBackup ? "Pasted, using TinyASR" : "Pasted")
            copyButton(isMain: false)
        case .written(.refused, _), .written(.unconfirmed, _):
            Text("Not written. Your text is ready")
            copyButton(isMain: true)
        case .noSpeech: Text("No speech heard")
        case .microphoneFailed: Text("The microphone did not start")
        case .listenerFailed:
            Text("Could not turn this into text")
            Button("Retry") { model.session.retry() }.buttonStyle(.ehkiRoundMain)
        case .cancelled:
            Text("Cancelled")
            Button("Undo") { model.session.undo() }
        }
    }

    @ViewBuilder
    private var target: some View {
        let place = model.session.currentPlace
        if !place.takesText {
            Text("Click where you want to write")
        } else if let name = place.appName {
            HStack(spacing: 7) {
                if let id = place.appBundleID, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                }
                Text(verbatim: name)
            }
        }
    }

    private func copyButton(isMain: Bool) -> some View {
        Button("Copy") {
            model.copyLast()
            model.session.dismiss()
        }
        .buttonStyle(isMain ? .ehkiRoundMain : .ehkiRound)
    }
}
