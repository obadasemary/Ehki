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
        .pickerStyle(.menu)
    }
}

struct TranslationNotice: View {
    let model: AppModel

    var body: some View {
        if let problem = model.session.translationProblem {
            Notice(text: Text(problem.reason(model.translation.chosenID))) {
                switch problem {
                case .overLimit: Button("Manage usage") { model.manageUsage() }
                case .signedOut: Button("Connect…") { model.navigation.go(to: .settings) }
                default: EmptyView()
                }
            }
        }
    }
}

struct TranslationSettings: View {
    let model: AppModel

    var body: some View {
        @Bindable var translation = model.translation
        if translation.chosen.isReady {
            Rows {
                Setting(title: "Write in English", detail: "Only dictations with Arabic in them are translated.") {
                    Toggle("Write in English", isOn: $translation.isOn).tint(Palette.accent)
                }
            }
        }
        ForEach(translation.accounts) { TranslationCard(model: model, account: $0) }
    }
}

private struct TranslationCard: View {
    let model: AppModel
    @Bindable var account: TranslationAccount

    var body: some View {
        if let trouble = account.trouble {
            Notice(text: trouble.text(for: account)) {
                if trouble == .notConfirmed { Button("Manage usage") { model.manageUsage() } }
            }
        }
        Rows {
            header
            if account.isReady {
                Setting(title: "Model", detail: "The ones your account offers.") { models }
                if let chosen = account.model, chosen.efforts.count > 1 {
                    Setting(
                        title: "Thinking",
                        detail: "The lowest is the fastest and uses the least of your plan. A high one can take too long, and then your words are written as spoken."
                    ) { thinking(chosen) }
                }
            }
            small("When this is on, the text of what you dictate in the Ehki app goes to OpenAI through your ChatGPT account, and Ehki asks OpenAI not to store it. Your voice is never sent. The keyboard always writes as spoken.")
        }
        .task(id: account.isConnected) { await account.loadModels() }
        .alert("You’re using your ChatGPT plan", isPresented: $account.isWelcoming) {
            Button("Got it") {}
            Button("Manage usage") { model.manageUsage() }
        } message: {
            Text("Translations use your ChatGPT plan, and nothing is sent until you turn on Write in English. You can see and limit the usage in ChatGPT’s settings.")
        }
    }

    @ViewBuilder
    private var header: some View {
        switch account.state {
        case .disconnected:
            VStack(alignment: .leading, spacing: 10) {
                name(Text(verbatim: account.id.name), Text("Uses your own ChatGPT Plus or Pro plan. You sign in on OpenAI’s page, in your browser."))
                buttons {
                    Button("Continue with ChatGPT") { account.connect() }.buttonStyle(.ehkiMain)
                    if account.hasConnectedBefore {
                        Button("Another account") { account.connect(asAnother: true) }.buttonStyle(.ehki)
                    }
                }
            }
        case .connecting:
            HStack(spacing: 12) {
                name(Text(verbatim: account.id.name), Text("Finish signing in, in your browser."))
                ProgressView()
                Button("Cancel") { account.cancelConnecting() }.buttonStyle(.ehkiSmall)
            }
        case let .connected(person):
            VStack(alignment: .leading, spacing: 10) {
                name(Text("Using ChatGPT plan"), Text(verbatim: TextDirection.isolated(person)))
                buttons {
                    Button("Manage usage") { model.manageUsage() }.buttonStyle(.ehki)
                    Button("Disconnect") { account.disconnect() }.buttonStyle(.ehkiDanger)
                }
            }
        case .disconnecting:
            HStack {
                name(Text(verbatim: account.id.name), Text(verbatim: ""))
                ProgressView()
            }
        }
    }

    private func name(_ title: Text, _ detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            title
            detail.font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func buttons(@ViewBuilder _ content: () -> some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8, content: content)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
    }

    private func small(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func thinking(_ chosen: TranslationModel) -> some View {
        Picker("Thinking", selection: $account.effort) {
            ForEach(chosen.efforts, id: \.self) { effort in
                if effort == chosen.efforts.first {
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
            Picker("Model", selection: $account.model) {
                ForEach(account.models) { Text(verbatim: $0.name).tag(Optional($0)) }
            }
        }
    }
}
