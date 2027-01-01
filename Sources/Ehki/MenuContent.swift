import EhkiCore
import SwiftUI

struct MenuContent: View {
    let model: AppModel

    var body: some View {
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
        Picker("Listener", selection: Binding(get: { model.listener }, set: { model.choose($0) })) {
            Text("TinyASR: fast, with punctuation").tag(Listener.tinyASR)
            Text(model.download == .installed ? "QwenCleo: English words in English letters" : "QwenCleo: download…").tag(Listener.qwenCleo)
        }
        .pickerStyle(.inline)
        Divider()
        Button("Settings…") { model.windows.show(model, .settings) }.keyboardShortcut(",")
        Button("Quit Ehki") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
