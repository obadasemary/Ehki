import EhkiCore
import SwiftUI

struct HomePage: View {
    let model: AppModel
    @Environment(\.isNarrow) private var isNarrow
    @State private var isTesting = false

    var body: some View {
        PageView(title: "Home") {
            Problems(model: model)
            VStack(alignment: .leading, spacing: 12) {
                facts
                if isTesting { MicrophoneLevel(model: model) }
            }
            .card()
            SectionTitle("Today")
            today
            if model.history.wordsThisWeek > 0 {
                Button { model.navigation.go(to: .numbers) } label: {
                    HStack(spacing: 5) {
                        Text("\(model.history.wordsThisWeek) words this week").font(.system(size: 13))
                        Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(Palette.dim)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Numbers")
            }
        }
    }

    private var facts: some View {
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return layout {
            fact("Keys for speaking") {
                Button { model.windows.show(model, .settings) } label: { Text(verbatim: SpeakingKeys.title(of: model.settings.speakingKeys)) }
            }
            divider
            fact("Microphone") {
                MicrophonePicker(model: model, showsName: true)
                Button(isTesting ? "Stop" : "Test") { isTesting.toggle() }
                    .buttonStyle(.ehkiSmall).disabled(!model.canListen)
            }
            divider
            fact("Listener") { ListenerPicker(model: model) }
            divider
            fact("Write") { WritePicker(model: model) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private var divider: some View {
        if !isNarrow { Palette.line.frame(width: 1, height: 42) }
    }

    private func fact(_ title: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundStyle(Palette.dim)
            HStack(spacing: 6) { value() }.frame(minHeight: 26)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var today: some View {
        let history = model.history
        if !history.today.isEmpty {
            Rows {
                ForEach(history.today) { dictation in
                    DictationRow(dictation: dictation) {
                        Button("Fix a word") { model.navigation.fix(dictation) }.buttonStyle(.ehkiSmall)
                    }
                }
            }
        } else if history.limit == .off {
            EmptyMessage(
                symbol: "clock.badge.xmark", title: Text("History is off"),
                detail: Text("What you say is written and not kept. You can turn history on in Settings.")
            )
        } else if history.hasLoaded, history.problem == nil {
            EmptyMessage(
                symbol: "waveform", title: Text("Nothing yet today"),
                detail: Text(verbatim: model.howToSpeak)
            )
        }
    }
}

struct ListenerPicker: View {
    let model: AppModel

    var body: some View {
        Picker("Listener", selection: Binding(get: { model.listener }, set: { model.choose($0) })) {
            Text(verbatim: Listener.tinyASR.name).tag(Listener.tinyASR)
            Text(model.isInstalled(.qwenCleo) ? "QwenCleo" : "QwenCleo: download…").tag(Listener.qwenCleo)
            Text(model.isInstalled(.cohere) ? "Cohere 2B" : "Cohere 2B: download…").tag(Listener.cohere)
        }
    }
}

private struct Problems: View {
    let model: AppModel

    var body: some View {
        if !model.canListen {
            Notice(text: Text("Ehki cannot hear you. Allow the microphone.")) { Button("Allow…") { model.askForMicrophone() } }
        }
        if model.firstRun.access.state == .keysFailed { KeysNotice(model: model) }
        if !model.canType {
            Notice(text: Text("Ehki cannot notice the key or write for you. Allow Accessibility.")) {
                Button("Allow…") { model.askForAccessibility() }
            }
        }
        if model.isKeyboardBlocked { Notice(Text("Another app is blocking keyboard shortcuts")) }
        if model.isChosenMicrophoneMissing {
            Notice(text: Text("The microphone you chose is not connected, so the system one is used.")) {
                Button("Use system default") { model.settings.microphone = nil }
            }
        }
        ForEach(Listener.allCases, id: \.self) { listener in
            if case let .failed(reason) = model.downloads[listener] {
                Notice(text: Text(verbatim: "\(listener.name): \(reason)")) { Button("Try again") { model.install(listener) } }
            }
        }
        if model.words.saveFailed { Notice(Text("Your words could not be saved.")) }
        if model.words.wasDamaged {
            Notice(Text("Your words file was damaged. A copy of it was kept, and the list starts empty."))
        }
        HistoryProblem(history: model.history)
    }
}

struct HistoryProblem: View {
    let history: History
    @State private var isStartingOver = false

    var body: some View {
        switch history.problem {
        case .cannotOpen:
            Notice(text: withUnsaved(Text("History cannot be opened. Dictation still works."))) { again }
        case .madeByNewerVersion:
            Notice(withUnsaved(Text("History was made by a newer version of Ehki. Update Ehki to open it. Dictation still works.")))
        case .cannotSave:
            Notice(text: withUnsaved(Text("The last change to history could not be saved. Dictation still works."))) { again }
        case .cannotRead:
            Notice(text: withUnsaved(Text("History cannot be read. Dictation still works."))) { again }
        case .lostKey:
            Notice(text: withUnsaved(Text("The key that opens your history is missing or changed. Dictation still works."))) {
                again
                Button("Start a new history…") { isStartingOver = true }
                    .confirmationDialog("Start a new history?", isPresented: $isStartingOver) {
                        Button("Start a new history") { history.startOver() }
                    } message: {
                        Text("The old one is moved aside on this Mac, not deleted. It cannot be read without its key.")
                    }
            }
        case nil:
            if history.unreadable > 0 { Notice(Text("\(history.unreadable) dictations could not be read.")) }
        }
    }

    private func withUnsaved(_ text: Text) -> Text {
        var text = text
        if history.unsavedCount > 0 {
            text = text + Text(verbatim: " ") + Text("\(history.unsavedCount) dictations are not saved yet, and are lost if you quit Ehki.")
        }
        if history.hasUnsavedChanges {
            text = text + Text(verbatim: " ") + Text("A change to history is not saved yet, and is lost if you quit Ehki.")
        }
        return text
    }

    private var again: some View {
        Button("Try again") { history.tryAgain() }
    }
}
