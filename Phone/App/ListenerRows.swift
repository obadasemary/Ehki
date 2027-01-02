import EhkiCore
import SwiftUI

struct TinyASRRow: View {
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        ListenerRow(name: Listener.tinyASR.name, detail: "Fast, and inside Ehki. It works without the internet.", isChosen: isChosen, choose: choose)
    }
}

struct CohereRow: View {
    let model: AppModel
    let download: ModelDownload
    @State private var isRemoving = false
    @State private var isCancelling = false
    private let name = Listener.cohere.name

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ListenerRow(
                name: name, size: "2.35 GB",
                detail: "Writes most English words in English letters by itself, and adds punctuation. Works only while Ehki is open in front.",
                isChosen: model.listener == .cohere, choose: download.isInstalled ? { model.settings.listener = .cohere } : nil
            )
            if let trouble = download.trouble {
                Label { trouble.text(name, space: Listener.cohere.spaceNeeded) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(.system(size: 12)).foregroundStyle(Palette.warning).fixedSize(horizontal: false, vertical: true)
            }
            actions.buttonStyle(.ehkiSmall)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch download.state {
        case let .absent(part):
            if part > 0 {
                let percent = part.formatted(.percent.precision(.fractionLength(0)).locale(AppLanguage.locale))
                note("Paused at \(percent). Download continues from there.")
            }
            HStack(spacing: 8) {
                Button { download.start() } label: { Text(download.trouble != nil ? "Try again" : part > 0 ? "Resume" : "Download") }
                    .accessibilityLabel(Text("Download Cohere 2B, 2.35 GB"))
                if part > 0 {
                    Button("Cancel") { isCancelling = true }
                        .confirmationDialog("Cancel the download?", isPresented: $isCancelling, titleVisibility: .visible) {
                            Button("Delete what was downloaded", role: .destructive) { download.remove() }
                        }
                }
            }
        case let .running(part):
            note("Keep Ehki open until it finishes. If you leave, it continues when you come back.")
            HStack(spacing: 12) {
                ProgressView(value: part).tint(Palette.accent).accessibilityLabel(Text("Downloading Cohere 2B"))
                Group {
                    if part < 1 { Text(part, format: .percent.precision(.fractionLength(0))).monospacedDigit() } else { Text("Checking…") }
                }
                .font(.system(size: 12)).accessibilityHidden(part < 1)
                Button("Pause") { download.pause() }
            }
        case .installed:
            Button("Remove", role: .destructive) { isRemoving = true }
                .accessibilityLabel(Text("Remove \(name)"))
                .disabled(model.session.isBusy)
                .confirmationDialog("Remove \(name) from this Mac?", isPresented: $isRemoving, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { model.removeCohere() }
                } message: {
                    Text("This frees 2.35 GB. Using it again means downloading it again.")
                }
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }
}

private struct ListenerRow: View {
    let name: String
    var size: LocalizedStringKey?
    let detail: LocalizedStringKey
    let isChosen: Bool
    let choose: (() -> Void)?

    var body: some View {
        if let choose {
            Button(action: choose) { description }.buttonStyle(.plain).accessibilityAddTraits(isChosen ? .isSelected : [])
        } else {
            description
        }
    }

    private var description: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(verbatim: name)
                    if let size { Text(size).font(.system(size: 12)).foregroundStyle(Palette.dim) }
                }
                Text(detail).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isChosen { Image(systemName: "checkmark").foregroundStyle(Palette.accent).accessibilityHidden(true) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
