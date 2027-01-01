import EhkiCore
import SwiftUI

struct FirstRunPage: View {
    let model: AppModel

    private var firstRun: FirstRun { model.firstRun }

    var body: some View {
        VStack(spacing: 0) {
            if !firstRun.isReplaying { StepRow(current: firstRun.step).padding(.top, 14) }
            Group {
                switch firstRun.step {
                case .look: LookStep(model: model)
                case .microphone: MicrophoneStep(model: model)
                case .accessibility: AccessibilityStep(model: model)
                case .tryIt: TryItStep(model: model)
                }
            }
            .frame(maxHeight: .infinity)
            buttons
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var buttons: some View {
        HStack {
            if firstRun.step != .look, firstRun.flow.trial != .arrived { Button("Back") { firstRun.goBack() }.buttonStyle(.ehki) }
            Spacer()
            if firstRun.isReplaying {
                Button("Done") { firstRun.leave() }.buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction)
            } else if firstRun.step != .tryIt {
                Button("Continue") { firstRun.goOn() }.buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction).disabled(!firstRun.canGoOn)
            } else if firstRun.flow.trial == .arrived {
                Button("Start using Ehki") { firstRun.finish() }.buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction)
            } else {
                Button("Skip for now") { firstRun.finish() }.buttonStyle(.ehki)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }
}

private struct StepRow: View {
    let current: FirstRunFlow.Step

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(showsAllNames: true)
            row(showsAllNames: false)
        }
        .padding(.horizontal, 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(current.title)
        .accessibilityValue(Text(verbatim: "\(current.rawValue + 1)/\(FirstRunFlow.Step.allCases.count)"))
    }

    private func row(showsAllNames: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(FirstRunFlow.Step.allCases, id: \.self) { step in
                if step != .look { Palette.line.frame(minWidth: 10, maxWidth: .infinity).frame(height: 1) }
                HStack(spacing: 6) {
                    dot(step)
                    if showsAllNames || step == current { Text(step.title).fontWeight(step == current ? .semibold : .regular).fixedSize() }
                }
                .foregroundStyle(step == current ? Palette.ink : Palette.dim)
            }
        }
        .font(.system(size: 12))
    }

    private func dot(_ step: FirstRunFlow.Step) -> some View {
        let isDone = step.rawValue < current.rawValue
        return Group {
            if isDone {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.card)
            } else {
                Text(verbatim: "\(step.rawValue + 1)").font(.system(size: 11, weight: .semibold))
            }
        }
        .frame(width: 20, height: 20)
        .background(isDone ? Palette.good : .clear, in: .circle)
        .overlay(Circle().strokeBorder(isDone ? Palette.good : step == current ? Palette.ink : Palette.line))
    }
}

extension FirstRunFlow.Step {
    var title: LocalizedStringKey {
        switch self {
        case .look: "See it"
        case .microphone: "Microphone"
        case .accessibility: "Accessibility"
        case .tryIt: "Try it"
        }
    }
}

private struct PermissionRow: View {
    let reason: LocalizedStringKey
    let isAllowed: Bool
    var showsButton = true
    let ask: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(reason).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if isAllowed {
                Label("Allowed", systemImage: "checkmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.good).fixedSize()
            } else if showsButton {
                Button("Allow…", action: ask).buttonStyle(.ehkiMain)
            }
        }
    }
}

private struct MicrophoneRow: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MicrophonePicker(model: model, showsName: true).labelsHidden().fixedSize()
            MicrophoneLevel(model: model)
        }
    }
}

private struct MicrophoneStep: View {
    let model: AppModel

    var body: some View {
        PageView(title: "Let Ehki hear you") {
            Rows {
                PermissionRow(
                    reason: "To hear you when you dictate.", isAllowed: model.canListen, showsButton: !model.firstRun.isMicrophoneRefused
                ) { model.askForMicrophone() }
                if model.canListen { MicrophoneRow(model: model) }
            }
            if model.firstRun.isMicrophoneRefused {
                Notice(text: Text("The microphone is off for Ehki. Turn it on in System Settings.")) {
                    Button("Open System Settings") { model.askForMicrophone() }
                }
            }
        }
    }
}

private struct AccessibilityStep: View {
    let model: AppModel

    var body: some View {
        PageView(title: "Let Ehki write for you") {
            Rows {
                PermissionRow(reason: "To notice the key and put text where your cursor is.", isAllowed: model.canType) {
                    model.askForAccessibility()
                }
            }
            Text("It does not save what you type.").font(.system(size: 13)).foregroundStyle(Palette.dim)
            switch model.firstRun.access.state {
            case .starting:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Starting…")
                }
            case .keysFailed: KeysNotice(model: model)
            default: EmptyView()
            }
        }
    }
}

private struct TryItStep: View {
    let model: AppModel
    @State private var practice: String
    @FocusState private var isInBox: Bool

    init(model: AppModel, practice: String = "") {
        self.model = model
        _practice = State(initialValue: practice)
    }

    private var trial: FirstRunFlow.Trial { model.firstRun.flow.trial }

    var body: some View {
        PageView(title: "Say anything") {
            if model.firstRun.access.state == .keysFailed { KeysNotice(model: model) }
            Text(verbatim: model.howToSpeak).foregroundStyle(Palette.dim)
            TextEditor(text: $practice)
                .font(.system(size: 16))
                .scrollContentBackground(.hidden)
                .focused($isInBox)
                .overlay(alignment: .topLeading) {
                    if practice.isEmpty {
                        Text("Your words land here").font(.system(size: 16)).foregroundStyle(Palette.dim).padding(.leading, 5)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .frame(height: 96)
                .card(padding: 10)
                .accessibilityLabel("Practice text")
            switch trial {
            case .ready: EmptyView()
            case .heardNothing:
                Notice(Text("Ehki heard nothing. Check the microphone, then try again."))
                Rows { MicrophoneRow(model: model) }
            case .missedTheBox:
                Notice(Text("That did not land in the box. Click inside it, then try again."))
            case .arrived:
                Label("It works. That is all.", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.good)
                Button("Want better English words? See Listeners") { model.firstRun.seeListeners() }.buttonStyle(.ehkiSmall)
            }
        }
        .onAppear { isInBox = true }
    }
}
