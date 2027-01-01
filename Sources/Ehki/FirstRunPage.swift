import SwiftUI

struct FirstRunPage: View {
    let model: AppModel
    @State private var practice = ""

    var body: some View {
        PageView(title: "Speak, and it is written") {
            Text("Your voice stays on this Mac.").foregroundStyle(Palette.dim).padding(.top, -10)
            Rows {
                VStack(alignment: .leading, spacing: 10) {
                    step(1, "Microphone", "To hear you when you dictate.", isDone: model.canListen) { model.askForMicrophone() }
                    if model.canListen {
                        VStack(alignment: .leading, spacing: 6) {
                            MicrophonePicker(model: model).labelsHidden().fixedSize()
                            MicrophoneLevel(model: model)
                        }
                        .padding(.leading, 36)
                    }
                }
                step(2, "Accessibility", "To notice the key and put text where your cursor is.", isDone: model.canType) {
                    model.askForAccessibility()
                }
            }
            SectionTitle("Who listens")
            ListenerCards(model: model)
            SectionTitle("Try it: click below first.")
            Text(verbatim: model.howToSpeak).font(.system(size: 13)).foregroundStyle(Palette.dim)
            TextEditor(text: $practice)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .frame(height: 64)
                .card(padding: 8)
                .accessibilityLabel("Practice text")
            HStack {
                Spacer()
                Button("Done") { model.settings.finishedSetup = true }
                    .buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction).disabled(!model.canListen || !model.canType)
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func step(
        _ number: Int, _ title: LocalizedStringKey, _ reason: LocalizedStringKey, isDone: Bool, ask: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Group {
                if isDone {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.card)
                        .accessibilityLabel("Allowed")
                } else {
                    Text(verbatim: "\(number)").font(.system(size: 12, weight: .semibold))
                }
            }
            .frame(width: 24, height: 24)
            .background(isDone ? Palette.good : .clear, in: .circle)
            .overlay(Circle().strokeBorder(isDone ? Palette.good : Palette.line))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(reason).font(.system(size: 12)).foregroundStyle(Palette.dim)
            }
            Spacer(minLength: 8)
            if isDone {
                Text("Allowed").font(.system(size: 12)).foregroundStyle(Palette.good)
            } else {
                Button("Allow…", action: ask).buttonStyle(.ehkiSmall)
            }
        }
    }
}
