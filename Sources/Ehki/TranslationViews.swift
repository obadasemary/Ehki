import EhkiCore
import EhkiTranslation
import SwiftUI

struct WritePicker: View {
    let model: AppModel

    var body: some View {
        Picker("Write", selection: Binding(get: { model.translation.writesEnglish }, set: { model.write(inEnglish: $0) })) {
            Text("As spoken").tag(false)
            Text(model.translation.chosen.isReady ? "In English" : "In English: connect a translator…").tag(true)
        }
    }
}

struct TranslationSettings: View {
    let model: AppModel
    var asking: TranslatorID?
    private var translation: Translation { model.translation }

    var body: some View {
        @Bindable var translation = model.translation
        if !translation.ready.isEmpty {
            Rows {
                if translation.chosen.isReady {
                    Setting(title: "Write in English", detail: "Only dictations with Arabic in them are translated.") {
                        Toggle("Write in English", isOn: $translation.isOn).toggleStyle(.switch).tint(Palette.accent)
                    }
                }
                if translation.choices.count > 1 {
                    Setting(title: "Translate with", detail: "Text goes only to this one. If it fails, your words are written as spoken.") {
                        Picker("Translate with", selection: Binding(get: { translation.chosenID }, set: { translation.choose($0) })) {
                            ForEach(translation.choices) { Text(verbatim: $0.id.name).tag($0.id) }
                        }
                    }
                }
            }
        }
        ForEach(translation.accounts) { account in
            TranslationAccountCard(
                model: model, account: account, canSwitch: translation.accounts.count(where: \.isConnected) > 1 || !account.isSwitchedOn,
                isAsking: account.id == asking
            )
        }
    }
}

private struct TranslationAccountCard: View {
    let model: AppModel
    let account: TranslationAccount
    let canSwitch: Bool
    @State var isAsking: Bool
    @State private var key = ""
    @State private var isRemoving = false
    @State private var isSeen = false

    var body: some View {
        @Bindable var account = account
        if let trouble = account.trouble {
            Notice(text: trouble.text(for: account)) {
                if trouble == .notConfirmed, account.id == .chatGPT { Button("Manage usage") { model.manageUsage(account.id) } }
            }
        }
        Rows {
            header
            if account.isConnected, let update = account.toolUpdate { ToolUpdateRow(account: account, update: update) }
            if account.isConnected, let update = account.modelUpdate {
                ModelUpdateRow(update: update, name: account.id.name, space: account.spaceNeeded.spaceNeeded)
            }
            if isAsking, account.state == .disconnected { question }
            if account.isDownload, !account.isConnected, model.place.memory < Self.comfortableMemory {
                Label {
                    Text("This Mac has less than 24 GB of memory, so this may be slow. 24 GB is our estimate, not something we tested.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(.system(size: 12)).foregroundStyle(Palette.warning)
            }
            if account.isReady, !account.isDownload {
                Setting(title: "Model", detail: account.id == .claudeCode ? "Some of them may need a bigger Claude plan." : "The ones your account offers.") {
                    models
                }
                if let model = account.model, model.efforts.count > 1 {
                    Setting(
                        title: "Thinking",
                        detail: "The lowest is the fastest and uses the least of your plan. A high one can take too long, and then your words are written as spoken."
                    ) { thinking(model) }
                }
            }
            if account.isConnected || account.id == .chatGPT { note(account.id.privacy) }
            if account.isConnected, account.toolUpdate != nil {
                note("When you open this part of Settings, at most once a day, Ehki asks the tool’s download page which version is the newest. Nothing about you is sent, and nothing is updated without your yes.")
            }
        }
        .task(id: account.isConnected) { await account.loadModels() }
        .onScrollVisibilityChange(threshold: 0.2) { isSeen = $0 }
        .task(id: isSeen && account.isConnected) { if isSeen { await account.lookForUpdates() } }
        .alert("You’re using your ChatGPT plan", isPresented: $account.isWelcoming) {
            Button("Got it") {}
            Button("Manage usage") { model.manageUsage(account.id) }
        } message: {
            Text("Translations use your ChatGPT plan, and nothing is sent until you turn on Write in English. You can see and limit the usage in ChatGPT’s settings.")
        }
    }

    private static let comfortableMemory: UInt64 = 24 << 30

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ detail: Text, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                title
                detail.font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            buttons()
        }
        .frame(minHeight: 24)
    }

    private var title: Text {
        switch account.id {
        case .gemma: Text("Translate on this Mac")
        case .chatGPT where account.isConnected: Text("Using ChatGPT plan")
        default: Text(verbatim: account.id.name)
        }
    }

    private var pausedAt: Text {
        Text("Paused at \(account.downloaded.formatted(.percent.precision(.fractionLength(0)))). Download continues from there.")
    }

    @ViewBuilder
    private var header: some View {
        switch account.state {
        case .disconnected where account.isDownload:
            row(account.downloaded > 0 ? Text(account.id.offer) + Text(verbatim: "\n") + pausedAt : Text(account.id.offer)) {
                HStack(spacing: 8) {
                    if account.canBeRemoved { removeButton }
                    Button("Download") { account.connect() }.buttonStyle(.ehkiSmall)
                }
                .fixedSize()
            }
        case .connecting where account.isDownload:
            row(Text(account.id.offer)) {
                VStack(alignment: .trailing, spacing: 4) {
                    ProgressView(value: account.downloaded).tint(Palette.accent).frame(width: 90)
                    HStack {
                        if account.downloaded < 1 {
                            Text(account.downloaded, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        } else {
                            Text("Checking…")
                        }
                        Button("Pause") { account.cancelConnecting() }.buttonStyle(.ehkiSmall)
                    }
                    .font(.caption)
                }
                .fixedSize()
            }
        case .disconnected:
            row(Text(account.id.offer)) {
                HStack(spacing: 8) {
                    if account.canBeRemoved { Button("Remove") { account.disconnect() }.buttonStyle(.ehkiDanger) }
                    if account.isBrowserAccount {
                        if account.hasConnectedBefore {
                            Button("Another account") { account.connect(asAnother: true) }.buttonStyle(.ehkiSmall)
                        }
                        Button("Continue with ChatGPT") { account.connect() }.buttonStyle(.ehkiMain)
                    } else if !isAsking {
                        Button("Connect…") { isAsking = true }.buttonStyle(.ehkiSmall)
                    }
                }
                .fixedSize()
            }
        case .connecting:
            row(Text(account.isBrowserAccount ? "Finish signing in, in your browser." : "Checking…")) {
                ProgressView().controlSize(.small)
                Button("Cancel") { account.cancelConnecting() }.buttonStyle(.ehkiSmall)
            }
        case let .connected(name):
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    title
                    Text(verbatim: name).font(.system(size: 12)).foregroundStyle(Palette.dim).lineLimit(1).truncationMode(.middle)
                    if let version = account.toolUpdate?.installed?.version.description {
                        Text("Version \(version)").font(.system(size: 12)).foregroundStyle(Palette.dim)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if account.id.usagePage != nil { Button("Manage usage") { model.manageUsage(account.id) }.buttonStyle(.ehkiSmall) }
                if account.isDownload { removeButton } else { Button("Disconnect") { account.disconnect() }.buttonStyle(.ehkiDanger) }
                if canSwitch {
                    Toggle(isOn: Binding(get: { account.isSwitchedOn }, set: { account.switchOn($0) })) { Text("Use \(account.id.name)") }
                        .toggleStyle(.switch).tint(Palette.accent).labelsHidden()
                }
            }
        case .disconnecting:
            row(Text(verbatim: "")) { ProgressView().controlSize(.small) }
        }
    }

    private var removeButton: some View {
        Button("Remove", role: .destructive) { isRemoving = true }.buttonStyle(.ehkiDanger)
            .confirmationDialog("Remove \(account.id.name) from this Mac?", isPresented: $isRemoving) {
                Button("Remove", role: .destructive) { account.disconnect() }
            } message: {
                Text("This frees the space it takes. Using it again means downloading it again.")
            }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(account.id.warning).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle") }
                .font(.system(size: 13)).foregroundStyle(Palette.warning)
            if let page = account.id.keysPage {
                SecureField("API key", text: $key).textFieldStyle(.roundedBorder).onSubmit(agree)
                Link("Get a key", destination: page).font(.system(size: 12))
            }
            HStack(spacing: 8) {
                Button("I understand, connect", action: agree).buttonStyle(.ehkiMain).disabled(account.id.keysPage != nil && key.isEmpty)
                Button("Cancel") { stopAsking() }.buttonStyle(.ehkiSmall)
            }
        }
    }

    private func agree() {
        if account.id.keysPage == nil {
            account.connect()
        } else {
            guard !key.isEmpty else { return }
            account.connect(key: key)
        }
        stopAsking()
    }

    private func stopAsking() {
        key = ""
        isAsking = false
    }

    private func thinking(_ model: TranslationModel) -> some View {
        Picker("Thinking", selection: Bindable(account).effort) {
            ForEach(model.efforts, id: \.self) { effort in
                if effort == model.efforts.first {
                    (Text(effort.name) + Text(verbatim: " · ") + Text("fastest")).tag(Optional(effort))
                } else {
                    Text(effort.name).tag(Optional(effort))
                }
            }
        }
    }

    @ViewBuilder
    private var models: some View {
        if account.models.isEmpty {
            HStack(spacing: 8) {
                if let name = account.model?.name { Text(verbatim: name).foregroundStyle(Palette.dim) }
                Button("Load models") { Task { await account.loadModels() } }.buttonStyle(.ehkiSmall)
            }
        } else {
            Picker("Model", selection: Bindable(account).model) {
                ForEach(account.models) { Text(verbatim: $0.name).tag(Optional($0)) }
            }
        }
    }
}

private extension TranslatorID {
    var offer: LocalizedStringKey {
        switch self {
        case .chatGPT: "Uses your own ChatGPT Plus or Pro plan. You sign in on OpenAI’s page, in your browser."
        case .gemma:
            "Downloads Gemma 4 12B, a free model by Google. It needs no account, and nothing leaves this Mac. It takes 7 GB of disk, and about 8 GB of memory while in use."
        case .claudeCode: "Uses the Claude Code app already on this Mac, with your own Claude plan."
        case .claudeKey: "Uses your own Anthropic API key. You pay Anthropic for what you use."
        case .antigravity: "Uses the Antigravity command line app (agy) already on this Mac, with your own Google plan."
        case .geminiKey: "Uses your own Gemini API key from Google AI Studio."
        }
    }

    var warning: LocalizedStringKey {
        switch self {
        case .chatGPT, .gemma: ""
        case .claudeCode:
            "Anthropic does not clearly say that an app like Ehki may use your Claude plan this way. It could stop working, or count as breaking their rules. Each translation uses your plan’s limits. Anthropic may learn from the text, unless you turn that off in Claude’s settings."
        case .claudeKey:
            "Anthropic’s terms say API keys are for business use, not personal use. Connect only if those terms fit you. Each translation is billed to your key."
        case .antigravity:
            "Google’s terms allow running agy from other apps, but Google has also said personal plans may not be used this way, and it can suspend your Antigravity access. Google may read the text and learn from it, unless you turn that off in Antigravity’s settings."
        case .geminiKey:
            "Google’s terms say this is for people 18 or older, for professional use and not personal use. With a free key, Google may read the text and learn from it. In Europe (EEA), Switzerland and the UK, use a paid key."
        }
    }

    var privacy: LocalizedStringKey {
        switch self {
        case .chatGPT:
            "When this is on, the text of a dictation goes to OpenAI through your ChatGPT account, and Ehki asks OpenAI not to store it. Your voice stays on this Mac, and text for a password field is not sent."
        case .gemma:
            "Nothing leaves this Mac. It uses about 8 GB of memory while in use, and leaves memory after 15 minutes without use."
        case .claudeCode:
            "The text goes to Anthropic through Claude Code, and Ehki asks it not to save the chat on this Mac. If you turned on its debug logs, they may keep the text. Your voice is never sent."
        case .claudeKey:
            "The text goes to Anthropic with your key, which is kept in your Keychain. Anthropic may keep the text for about 30 days. Your voice is never sent."
        case .antigravity:
            "The text goes to Google through agy, which saves each chat on this Mac. Ehki deletes its own right after each translation, but a copy can stay if that fails. Your voice is never sent."
        case .geminiKey:
            "The text goes to Google with your key, which is kept in your Keychain, and Ehki asks Google not to store the chat. Your voice is never sent."
        }
    }
}

struct TranslationResult: View {
    let model: AppModel
    let problem: TranslationProblem
    let wasWritten: Bool

    var body: some View {
        if wasWritten { Text(problem.reason(asked)).minimumScaleFactor(0.8) } else { Text("Not translated or written. Your text is ready") }
        if problem == .overLimit, wasWritten, asked.usagePage != nil {
            Button("Manage usage") { model.manageUsage(asked) }
        }
    }

    private var asked: TranslatorID { model.translation.asked ?? model.translation.chosenID }
}
