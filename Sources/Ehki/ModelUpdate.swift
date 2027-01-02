import EhkiCore
import Observation
import SwiftUI

@MainActor
@Observable
final class ModelUpdate {
    enum State: Equatable {
        case none
        case offered(Double)
        case running(Double)
        case done
        case failed(TranslationAccount.DownloadTrouble)
    }

    private(set) var state = State.none
    private let look: @Sendable () async -> Double?
    private let install: @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void
    private var work: Task<Void, Never>?

    init(
        look: @escaping @Sendable () async -> Double?, install: @escaping @Sendable (_ progress: @escaping @Sendable (Double) -> Void) async throws -> Void
    ) {
        self.look = look
        self.install = install
    }

    func check() async {
        guard work == nil else { return }
        let part = await look()
        guard work == nil else { return }
        state = part.map(State.offered) ?? .none
    }

    func start() {
        guard work == nil else { return }
        state = .running(0)
        work = Task {
            do {
                try await install { part in
                    Task { @MainActor [weak self] in
                        if case .running = self?.state { self?.state = .running(part) }
                    }
                }
                state = .done
            } catch {
                let part = await look()
                state = TranslationAccount.DownloadTrouble(error).map(State.failed) ?? part.map(State.offered) ?? .none
            }
            work = nil
        }
    }

    func pause() { work?.cancel() }

    func stop() async {
        work?.cancel()
        await work?.value
        state = .none
    }

    func waitUntilDone() async { await work?.value }
}

struct ModelUpdateRow: View {
    let update: ModelUpdate
    let name: String
    let space: String

    var body: some View {
        switch update.state {
        case .none: EmptyView()
        case let .offered(part):
            UpdateRow(text: offer(part)) { Button("Update") { update.start() } }
        case let .running(part):
            UpdateRow(text: Text("What you have keeps working until the new one is complete and checked.")) {
                VStack(alignment: .trailing, spacing: 4) {
                    ProgressView(value: part).tint(Palette.accent).frame(width: 90)
                    HStack {
                        if part < 1 { Text(part, format: .percent.precision(.fractionLength(0))).monospacedDigit() } else { Text("Checking…") }
                        Button("Pause") { update.pause() }
                    }
                    .font(.caption)
                }
            }
        case .done: UpdateRow(text: Text("Updated."), symbol: "checkmark.circle") { EmptyView() }
        case let .failed(trouble):
            UpdateRow(text: trouble.text(name, space: space), isProblem: true) { Button("Try again") { update.start() } }
        }
    }

    private func offer(_ part: Double) -> Text {
        let ready = Text("A newer version is ready, checked by Ehki.")
        guard part > 0 else { return ready }
        return ready + Text(verbatim: "\n") + Text("Paused at \(part.formatted(.percent.precision(.fractionLength(0)))). Download continues from there.")
    }
}

struct UpdateRow<Actions: View>: View {
    let text: Text
    var symbol = "arrow.down.circle"
    var isProblem = false
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 12) {
            Label { text.fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: isProblem ? "exclamationmark.triangle" : symbol) }
                .font(.system(size: 12)).foregroundStyle(isProblem ? Palette.warning : Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions.fixedSize()
        }
        .buttonStyle(.ehkiSmall)
        .frame(minHeight: 24)
    }
}

extension TranslationAccount.DownloadTrouble {
    init?(_ error: any Error) {
        switch error {
        case is CancellationError, URLError.cancelled: return nil
        case ModelStoreError.notEnoughSpace: self = .noSpace
        case ModelStoreError.badChecksum: self = .damaged
        default: self = .stopped
        }
    }

    func text(_ name: String, space: String) -> Text {
        switch self {
        case .noSpace: Text("Not enough free space. \(name) needs about \(space) GB.")
        case .damaged: Text("The downloaded file was damaged and was removed. Try again.")
        case .stopped: Text("The download stopped. Try again and it continues from where it was.")
        case .notRemoved: Text("\(name) could not be removed. Try again.")
        }
    }
}
