import AppKit
import EhkiCore
import SwiftUI

struct KeysSetting: View {
    let model: AppModel
    @State private var recorder = KeyRecorder()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Keys for speaking")
                Text("One key, or several together. Choose how each one starts. Esc cancels.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.settings.speakingKeys) { row($0) }
            if recorder.isRecording {
                HStack(spacing: 10) {
                    Image(systemName: "keyboard").foregroundStyle(Palette.accent).accessibilityHidden(true)
                    if recorder.recording.isEmpty {
                        Text("Press the keys together, then release")
                    } else {
                        Text(verbatim: recorder.recording.title).fontWeight(.semibold)
                    }
                    Spacer(minLength: 8)
                    Button("Cancel") { recorder.stop() }.buttonStyle(.ehkiSmall)
                }
            } else {
                Button("Add keys…") { recorder.start(model) }.buttonStyle(.ehkiSmall)
            }
            if let problem = recorder.problem {
                Group {
                    switch problem {
                    case .needsModifier: Text("This key is used for typing. Add Control, Option or Fn to it.")
                    case .alreadyUsed: Text("These keys are already in the list.")
                    }
                }
                .font(.system(size: 12)).foregroundStyle(Palette.danger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear { recorder.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in recorder.stop() }
    }

    private func row(_ keys: SpeakingKeys) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: keys.title).fontWeight(.medium).frame(maxWidth: .infinity, alignment: .leading)
            Picker("How to start", selection: Binding(get: { keys.style }, set: { model.use(keys, $0) })) {
                Text("Hold while speaking").tag(HoldKey.Style.hold)
                Text("Press once").tag(HoldKey.Style.press)
                Text("Press twice").tag(HoldKey.Style.doublePress)
            }
            .labelsHidden().fixedSize()
            Button { model.remove(keys) } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.plain).foregroundStyle(Palette.dim)
                .disabled(model.settings.speakingKeys.count == 1)
                .accessibilityLabel("Remove these keys")
        }
    }
}

@MainActor
@Observable
final class KeyRecorder {
    private(set) var isRecording = false
    private(set) var recording = KeyRecording()
    private(set) var problem: SpeakingKeys.Problem?
    @ObservationIgnored private var watcher: Any?
    @ObservationIgnored private weak var model: AppModel?

    func start(_ model: AppModel) {
        guard !isRecording else { return }
        self.model = model
        problem = nil
        recording = KeyRecording()
        isRecording = true
        model.keys.isPaused = true
        watcher = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { [weak self] event in
            MainActor.assumeIsolated { self?.receive(event) }
            return nil
        }
    }

    func stop() {
        guard isRecording else { return }
        watcher.map(NSEvent.removeMonitor)
        watcher = nil
        isRecording = false
        model?.keys.isPaused = false
    }

    private func receive(_ event: NSEvent) {
        let code = Int64(event.keyCode)
        switch event.type {
        case .keyDown where code == 53: stop()
        case .keyDown: recording.press(code)
        case .keyUp: finish(recording.release(code))
        default: finish(recording.change(ModifierKey.pressed(in: UInt64(event.modifierFlags.rawValue))))
        }
    }

    private func finish(_ keys: SpeakingKeys?) {
        guard let keys, let model else { return }
        stop()
        problem = model.add(keys)
    }
}
