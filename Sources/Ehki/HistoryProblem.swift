import SwiftUI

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
