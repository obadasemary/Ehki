import SwiftUI

struct FirstRunPage: View {
    let model: AppModel

    var body: some View {
        Group {
            switch model.firstRun.step {
            case .language: LanguageStep(model: model)
            case .look: ThemeStep(model: model)
            case .iCloud: if let iCloud = model.iCloud { ICloudStep(model: model, iCloud: iCloud) }
            case .microphone: MicrophoneStep(model: model)
            case .keyboard: KeyboardStep(model: model)
            case .practice: PracticeStep(model: model)
            }
        }
        .onThePage()
    }
}

private struct StepPage<Content: View>: View {
    let model: AppModel
    let title: LocalizedStringKey
    let next: LocalizedStringKey
    var canGoOn = true
    var skip: LocalizedStringKey?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            PageView(title: title) { content }.frame(maxWidth: 628, maxHeight: .infinity).padding(.top, 20)
            Palette.line.frame(height: 1)
            HStack {
                Button("Back") { model.firstRun.goBack() }.buttonStyle(.ehki)
                Spacer()
                if let skip { Button(skip) { model.firstRun.goOn() }.buttonStyle(.ehki) }
                if canGoOn { Button(next) { model.firstRun.goOn() }.buttonStyle(.ehkiMain) }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
        }
    }
}

private struct MicrophoneStep: View {
    let model: AppModel

    var body: some View {
        let isAllowed = model.canListen == true
        StepPage(model: model, title: "Let Ehki hear you", next: "Continue", canGoOn: isAllowed, skip: isAllowed ? nil : "Skip for now") {
            MarkView(form: .large, size: 120).frame(maxWidth: .infinity).padding(.vertical, 12)
            Text("Ehki listens only after you tap the button, and your voice stays on this device.").fixedSize(horizontal: false, vertical: true)
            Rows {
                HStack(spacing: 12) {
                    Image(systemName: isAllowed ? "checkmark.circle.fill" : "mic").foregroundStyle(isAllowed ? Palette.good : Palette.accent)
                    Text("Microphone").frame(maxWidth: .infinity, alignment: .leading)
                    if isAllowed {
                        Text("Allowed").foregroundStyle(Palette.dim)
                    } else {
                        Button("Allow…") { Task { await model.askForMicrophone() } }.buttonStyle(.ehkiMain)
                    }
                }
            }
            if model.canListen == false {
                Notice(text: Text("The microphone is off for Ehki. Turn it on in System Settings.")) { Button("Open Settings") { model.openSettings() } }
            }
        }
    }
}

private struct KeyboardStep: View {
    let model: AppModel

    var body: some View {
        StepPage(model: model, title: "Add the Ehki keyboard", next: "Continue", skip: nil) {
            KeyboardGuide(model: model)
        }
    }
}

struct KeyboardGuide: View {
    let model: AppModel

    var body: some View {
        Text("With it you speak in any app, and the text lands where you are writing.").fixedSize(horizontal: false, vertical: true)
        Rows {
            step(1, "Open Settings, then Keyboards.")
            step(2, "Turn on Ehki.")
            step(3, "Turn on Allow Full Access.")
            step(4, "In any app, hold the globe key and choose Ehki.")
        }
        Button { model.openSettings() } label: { Label("Open Settings", systemImage: "gear") }.buttonStyle(.ehkiMain)
        if model.hasKeyboard {
            Label {
                Text(model.keyboardWorks ? "The keyboard is added and ready." : "The keyboard is added. Allow Full Access, then open it once.")
            } icon: {
                Image(systemName: model.keyboardWorks ? "checkmark.circle.fill" : "keyboard")
                    .foregroundStyle(model.keyboardWorks ? Palette.good : Palette.accent)
            }
            .fixedSize(horizontal: false, vertical: true)
            .card()
        }
        SectionTitle("Why Full Access?")
        Text("iPhone and iPad do not let a keyboard use the microphone without it. The system warns that such a keyboard can send what you type. Ehki’s keyboard never uses the internet, and does not save what you type with your fingers. Without Full Access, typing still works.")
            .font(.system(size: 13)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(number)").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.link)
                .frame(width: 28, height: 28).background(Palette.wash, in: .circle).accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct KeyboardHelp: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PageView(title: "Add the Ehki keyboard") {
            Button("Done") { dismiss() }.buttonStyle(.ehki)
        } content: {
            KeyboardGuide(model: model)
        }
        .padding(.top, 20)
        .onThePage()
    }
}

private struct PracticeStep: View {
    let model: AppModel
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        StepPage(model: model, title: "Try it", next: "Start using Ehki", skip: nil) {
            Text("Tap the box, hold the globe key and choose Ehki. Then tap Speak and say anything.").fixedSize(horizontal: false, vertical: true)
            TextField("Practice text", text: $text, prompt: Text("Your words land here"), axis: .vertical)
                .lineLimit(4...8).focused($isTyping).multilineTextAlignment(.leading).padding(14).field(isFocused: isTyping)
            if !text.isEmpty {
                Label { Text("It works. That is all.") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.good) }.card()
            }
            Text("You can also open Ehki, tap Speak, and copy the text.").font(.system(size: 13)).foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
