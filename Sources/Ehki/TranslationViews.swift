import EhkiCore
import EhkiTranslation
import SwiftUI

struct WritePicker: View {
    let model: AppModel

    var body: some View {
        Picker("Write", selection: Binding(get: { model.translation.writesEnglish }, set: { model.write(inEnglish: $0) })) {
            Text("As spoken").tag(false)
            Text(model.translation.isConnected ? "In English" : "In English: connect ChatGPT…").tag(true)
        }
    }
}

struct TranslationSettings: View {
    let model: AppModel
    private var translation: Translation { model.translation }

    var body: some View {
        @Bindable var translation = model.translation
        if let trouble = translation.trouble {
            Notice(text: Text(trouble.text)) { if trouble == .notConfirmed { Button("Manage usage") { model.manageUsage() } } }
        }
        Rows {
            account
            if translation.isConnected {
                Setting(title: "Write in English", detail: "Only dictations with Arabic in them are translated.") {
                    Toggle("Write in English", isOn: $translation.isOn).toggleStyle(.switch).tint(Palette.on)
                }
                Setting(title: "Model", detail: "The ones your account offers.") { models }
                if let model = translation.model, model.efforts.count > 1 {
                    Setting(
                        title: "Thinking",
                        detail: "The lowest is the fastest and uses the least of your plan. A high one can take too long, and then your words are written as spoken."
                    ) {
                        Picker("Thinking", selection: $translation.effort) {
                            ForEach(model.efforts, id: \.self) { effort in
                                if effort == model.efforts.first {
                                    (Text(effort.name) + Text(verbatim: " · ") + Text("fastest")).tag(Optional(effort))
                                } else {
                                    Text(effort.name).tag(Optional(effort))
                                }
                            }
                        }
                    }
                }
            }
            Text("When this is on, the text of a dictation goes to OpenAI through your ChatGPT account, and Ehki asks OpenAI not to store it. Your voice stays on this Mac, and text for a password field is not sent.")
                .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        }
        .task(id: translation.isConnected) { await translation.loadModels() }
        .alert("You’re using your ChatGPT plan", isPresented: $translation.isWelcoming) {
            Button("Got it") {}
            Button("Manage usage") { model.manageUsage() }
        } message: {
            Text("Translations use your ChatGPT plan, and nothing is sent until you turn on Write in English. You can see and limit the usage in ChatGPT’s settings.")
        }
    }

    @ViewBuilder
    private var account: some View {
        switch translation.state {
        case .disconnected:
            Setting(title: "ChatGPT", detail: "Uses your own ChatGPT Plus or Pro plan. You sign in on OpenAI’s page, in your browser.") {
                HStack(spacing: 8) {
                    if translation.hasConnectedBefore {
                        Button("Another account") { translation.connect(asAnother: true) }.buttonStyle(.ehkiSmall)
                    }
                    Button("Continue with ChatGPT") { translation.connect() }.buttonStyle(.ehkiMain)
                }
            }
        case .connecting:
            Setting(title: "ChatGPT", detail: "Finish signing in, in your browser.") {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { translation.cancelConnecting() }.buttonStyle(.ehkiSmall)
                }
            }
        case let .connected(name):
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Using ChatGPT plan")
                    Text(verbatim: name).font(.system(size: 12)).foregroundStyle(Palette.dim).lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Manage usage") { model.manageUsage() }.buttonStyle(.ehkiSmall)
                Button("Disconnect") { translation.disconnect() }.buttonStyle(.ehkiDanger)
            }
        case .disconnecting:
            Setting(title: "ChatGPT") { ProgressView().controlSize(.small) }
        }
    }

    @ViewBuilder
    private var models: some View {
        if translation.models.isEmpty {
            HStack(spacing: 8) {
                if let name = translation.model?.name { Text(verbatim: name).foregroundStyle(Palette.dim) }
                Button("Load models") { Task { await translation.loadModels() } }.buttonStyle(.ehkiSmall)
            }
        } else {
            Picker("Model", selection: Bindable(translation).model) {
                ForEach(translation.models) { Text(verbatim: $0.name).tag(Optional($0)) }
            }
        }
    }
}

private extension TranslationEffort {
    var name: LocalizedStringKey {
        switch self {
        case .none: "No thinking"
        case .minimal: "Minimal"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Very high"
        case .max: "Highest"
        }
    }
}

private extension Translation.Trouble {
    var text: LocalizedStringKey {
        switch self {
        case .signIn(.declined): "ChatGPT was not connected, because it was not allowed in the browser."
        case .signIn(.planNotShared): "Ehki was not allowed to use your ChatGPT plan. Connect again and allow it."
        case .signIn(.differentAccount): "That is a different ChatGPT account. To use it, choose Another account."
        case .signIn(.offline): "There is no internet connection. Try again when you are online."
        case .signIn(.tookTooLong): "The sign-in took too long. Try again."
        case .signIn(.failed): "The sign-in did not work. Try again."
        case .signIn(.keychain), .keychain: "Ehki could not use the Keychain, where the sign-in is kept."
        case .modelsFailed: "The list of models could not be loaded."
        case .notConfirmed:
            "The sign-in was removed from this Mac, but OpenAI did not confirm it. You can also disconnect Ehki in ChatGPT’s settings."
        }
    }
}

struct TranslationResult: View {
    let model: AppModel
    let problem: TranslationProblem
    let wasWritten: Bool

    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).accessibilityHidden(true)
        if wasWritten { Text(reason).minimumScaleFactor(0.8) } else { Text("Not translated or written. Your text is ready") }
        if problem == .overLimit, wasWritten { Button("Manage usage") { model.manageUsage() }.controlSize(.small) }
    }

    private var reason: LocalizedStringKey {
        switch problem {
        case .offline: "Written as spoken: no internet"
        case .signedOut: "Written as spoken: connect ChatGPT again"
        case .overLimit: "Written as spoken: ChatGPT limit reached"
        case .tooSlow: "Written as spoken: ChatGPT was too slow"
        case .notAllowed: "Written as spoken: ChatGPT did not allow it"
        case .failed: "Written as spoken: ChatGPT had a problem"
        case .passwordField: "Written as spoken: password field"
        }
    }
}
