import EhkiCore
import SwiftUI

struct ListenerCards: View {
    let model: AppModel
    @State private var isRemoving = false

    var body: some View {
        VStack(spacing: 10) {
            card(.tinyASR, title: "TinyASR", detail: "Fastest, adds punctuation. English words come from the word list.", size: "Built in") {
                EmptyView()
            }
            card(
                .qwenCleo, title: "QwenCleo",
                detail: "Writes English words in English letters by itself. No punctuation. Uses about 3 GB of memory while working.",
                size: "2.5 GB"
            ) { download }
        }
    }

    private func card(
        _ listener: Listener, title: String, detail: LocalizedStringKey, size: LocalizedStringKey, @ViewBuilder extra: () -> some View
    ) -> some View {
        let isChosen = model.listener == listener
        let canChoose = listener == .tinyASR || model.download == .installed
        return HStack(alignment: .top, spacing: 12) {
            if canChoose {
                Button { model.choose(listener) } label: { description(title, detail, size, isChosen: isChosen) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
            } else {
                description(title, detail, size, isChosen: false).accessibilityElement(children: .combine)
            }
            extra().buttonStyle(.ehkiSmall)
        }
        .padding(12)
        .background(Palette.card, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isChosen ? Palette.voice : Palette.line, lineWidth: isChosen ? 1.5 : 1))
    }

    private func description(_ title: String, _ detail: LocalizedStringKey, _ size: LocalizedStringKey, isChosen: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isChosen ? Palette.voice : Palette.dim)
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
    private var download: some View {
        switch model.download {
        case .absent: Button("Download") { model.installQwenCleo() }
        case let .running(progress):
            VStack(alignment: .trailing, spacing: 4) {
                ProgressView(value: progress).frame(width: 90)
                HStack {
                    Text(progress, format: .percent.precision(.fractionLength(0))).font(.caption).monospacedDigit()
                    Button("Pause") { model.pauseDownload() }.controlSize(.small)
                }
            }
        case .installed:
            Button("Remove", role: .destructive) { isRemoving = true }
                .confirmationDialog("Remove QwenCleo from this Mac?", isPresented: $isRemoving) {
                    Button("Remove", role: .destructive) { model.removeQwenCleo() }
                } message: {
                    Text("This frees 2.5 GB. Using it again means downloading it again.")
                }
        case let .failed(reason):
            VStack(alignment: .trailing, spacing: 4) {
                Button("Try again") { model.installQwenCleo() }
                Text(reason).font(.caption).foregroundStyle(.red).frame(width: 150).multilineTextAlignment(.trailing)
            }
        }
    }
}
