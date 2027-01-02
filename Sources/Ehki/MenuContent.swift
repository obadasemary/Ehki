import EhkiCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel

    var body: some View {
        if let version = model.updates.waiting {
            Button("Update to Ehki \(version)…") { model.updates.check() }
            Divider()
        }
        Button("Open Ehki") { model.windows.show(model) }
        if !model.canListen || !model.canType {
            Button("Finish setup…") { model.windows.show(model, .home) }
        }
        Divider()
        if model.isKeyboardLocked {
            Text("Another app is blocking keyboard shortcuts")
        }
        Button(model.session.isBusy ? "Stop and write" : "Start dictation") { model.toggleFromMenu() }
            .disabled(!model.canListen)
        Button("Copy last dictation") { model.copyLast() }
            .disabled(model.lastText == nil)
        Button("Retry last dictation") { model.session.retry() }
            .disabled(!model.session.canRetry)
        Divider()
        MeetingMenu(model: model)
        Divider()
        Picker("Listener", selection: Binding(get: { model.listener }, set: { model.choose($0) })) {
            Text("TinyASR: fast, with punctuation").tag(Listener.tinyASR)
            Text(model.isInstalled(.qwenCleo) ? "QwenCleo: English words in English letters" : "QwenCleo: download…").tag(Listener.qwenCleo)
            Text(model.isInstalled(.cohere) ? "Cohere 2B: English words in English letters, with punctuation" : "Cohere 2B: download…")
                .tag(Listener.cohere)
        }
        .pickerStyle(.inline)
        Divider()
        WritePicker(model: model).pickerStyle(.inline)
        Divider()
        Button("How Ehki works") { model.firstRun.replay() }
        Button("Check for updates…") { model.updates.check() }.disabled(!model.updates.canCheck)
        Button("Settings…") { model.windows.show(model, .settings) }.keyboardShortcut(",")
        Button("Quit Ehki") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
