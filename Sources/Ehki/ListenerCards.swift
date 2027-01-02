import EhkiCore
import SwiftUI

struct ListenerCards: View {
    let model: AppModel
    @State private var removing: Listener?

    var body: some View {
        VStack(spacing: 10) {
            card(.tinyASR, title: "TinyASR", detail: "Fastest, adds punctuation. English words come from the word list.", size: "Built in") {
                EmptyView()
            }
            card(
                .qwenCleo, title: "QwenCleo",
                detail: "Writes English words in English letters by itself. No punctuation. Uses about 3 GB of memory while working.",
                size: "2.5 GB"
            ) { download(.qwenCleo, removal: "This frees 2.5 GB. Using it again means downloading it again.") }
            card(
                .cohere, title: "Cohere 2B",
                detail: "Writes most English words in English letters by itself, and adds punctuation. Uses about 2.6 GB of memory while working.",
                size: "2.35 GB"
            ) { download(.cohere, removal: "This frees 2.35 GB. Using it again means downloading it again.") }
        }
    }

    private func card(
        _ listener: Listener, title: String, detail: LocalizedStringKey, size: LocalizedStringKey, @ViewBuilder extra: () -> some View
    ) -> some View {
        let isChosen = model.listener == listener
        let canChoose = model.isInstalled(listener)
        return VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                if canChoose {
                    Button { model.choose(listener) } label: { description(title, detail, size, isChosen: isChosen) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                } else {
                    description(title, detail, size, isChosen: false).accessibilityElement(children: .combine)
                }
                extra().buttonStyle(.ehkiSmall)
            }
            if canChoose, let update = model.modelUpdates[listener] {
                ModelUpdateRow(update: update, name: listener.name, space: listener.spaceNeeded)
            }
        }
        .task { await model.modelUpdates[listener]?.check() }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Palette.card, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? Palette.accent : Palette.line, lineWidth: isChosen ? 1.5 : 1))
    }

    private func description(_ title: String, _ detail: LocalizedStringKey, _ size: LocalizedStringKey, isChosen: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isChosen ? Palette.accent : Palette.dim)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(verbatim: title).fontWeight(.semibold)
                    Text(size).font(.system(size: 12)).foregroundStyle(Palette.dim)
                }
                Text(detail).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    @ViewBuilder
    private func download(_ listener: Listener, removal: LocalizedStringKey) -> some View {
        switch model.downloads[listener] ?? .absent {
        case .absent: Button("Download") { model.install(listener) }
        case let .running(progress):
            VStack(alignment: .trailing, spacing: 4) {
                ProgressView(value: progress).tint(Palette.accent).frame(width: 90)
                HStack {
                    Text(progress, format: .percent.precision(.fractionLength(0))).font(.caption).monospacedDigit()
                    Button("Pause") { model.pauseDownload(of: listener) }.controlSize(.small)
                }
            }
        case .installed:
            Button("Remove", role: .destructive) { removing = listener }
                .confirmationDialog(
                    "Remove \(listener.name) from this Mac?", isPresented: Binding(get: { removing == listener }, set: { if !$0 { removing = nil } })
                ) {
                    Button("Remove", role: .destructive) { model.remove(listener) }
                } message: {
                    Text(removal)
                }
        case let .failed(reason):
            VStack(alignment: .trailing, spacing: 4) {
                Button("Try again") { model.install(listener) }
                Text(reason).font(.caption).foregroundStyle(Palette.danger).frame(width: 150).multilineTextAlignment(.trailing)
            }
        }
    }
}
