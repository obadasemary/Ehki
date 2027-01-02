import EhkiLibrary
import SwiftUI

struct Setting<Value: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            value.labelsHidden().fixedSize()
        }
        .frame(minHeight: 24)
    }
}

struct PrivacySettings: View {
    let model: AppModel
    @State private var isDeleting = false
    @State private var isShortening = false
    @State private var shorter = HistoryLimit.thirtyDays

    var body: some View {
        HistoryProblem(history: model.history)
        Rows {
            Setting(
                title: "Keep history",
                detail: sharesHistory
                    ? "Only text, encrypted, on this Mac and in your iCloud. Text written in a password field is never kept."
                    : "Only text, encrypted, on this Mac. Text written in a password field is never kept."
            ) {
                Picker("Keep history", selection: Binding(get: { model.settings.historyLimit }, set: { choose($0) })) {
                    Text("Until I delete it").tag(HistoryLimit.forever)
                    Text("1 year").tag(HistoryLimit.year)
                    Text("180 days").tag(HistoryLimit.oneEightyDays)
                    Text("90 days").tag(HistoryLimit.ninetyDays)
                    Text("30 days").tag(HistoryLimit.thirtyDays)
                    Text("Off").tag(HistoryLimit.off)
                }
                .confirmationDialog(question, isPresented: $isShortening) {
                    Button("Delete older dictations", role: .destructive) { model.keepHistory(shorter) }
                } message: {
                    Text("Anything older is deleted now, and cannot be brought back.")
                }
            }
            if model.settings.historyLimit == .off {
                Text("Nothing new is saved. What was saved before stays until you delete it.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim)
            }
            Setting(
                title: "Sound",
                detail: "The last dictation stays in memory until the next one, or 5 minutes, for Undo and Retry. It is never saved to a file."
            ) { EmptyView() }
            Button("Delete all history…") { isDeleting = true }.buttonStyle(.ehkiDanger)
                .confirmationDialog("Delete all history?", isPresented: $isDeleting) {
                    if sharesHistory {
                        Button("Delete from this Mac only", role: .destructive) { model.history.deleteAll() }
                        Button("Delete everywhere", role: .destructive) { model.history.deleteAll(everywhere: true) }
                    } else {
                        Button("Delete all history", role: .destructive) { model.history.deleteAll() }
                    }
                } message: {
                    Text(sharesHistory
                        ? "Everywhere means this Mac, your iCloud, and your other devices that share the history. Your words stay. It cannot be undone."
                        : "Every saved dictation is deleted from this Mac, and so is any older history that was moved aside. Your words stay. It cannot be undone.")
                }
        }
    }

    private var sharesHistory: Bool { model.iCloud?.sharesHistory == true }

    private func choose(_ limit: HistoryLimit) {
        guard limit.mayDelete(after: model.settings.historyLimit) else {
            model.keepHistory(limit)
            return
        }
        shorter = limit
        isShortening = true
    }

    private var question: LocalizedStringKey {
        switch shorter {
        case .ninetyDays: "Keep only the last 90 days?"
        case .oneEightyDays: "Keep only the last 180 days?"
        case .year: "Keep only the last 365 days?"
        default: "Keep only the last 30 days?"
        }
    }
}
