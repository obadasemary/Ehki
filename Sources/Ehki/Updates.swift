import Combine
import Observation
import Sparkle
import SwiftUI

@MainActor
@Observable
final class Updates {
    private(set) var canCheck = false
    private(set) var canDownloadByItself = false
    private(set) var waiting: String?
    private(set) var ready: String?
    var checksByItself = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyChecksForUpdates != checksByItself else { return }
            updater.automaticallyChecksForUpdates = checksByItself
        }
    }
    var downloadsByItself = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyDownloadsUpdates != downloadsByItself else { return }
            updater.automaticallyDownloadsUpdates = downloadsByItself
        }
    }

    @ObservationIgnored private(set) lazy var reminder = UpdateReminder { [weak self] in self?.waiting = $0 } ready: { [weak self] version, install in
        self?.ready = version
        self?.install = install
    }
    @ObservationIgnored private var install: () -> Void = {}
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var watching: Set<AnyCancellable> = []

    func start() {
        guard controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: reminder, userDriverDelegate: reminder)
        self.controller = controller
        watch(\.canCheckForUpdates) { $0.canCheck = $1 }
        watch(\.allowsAutomaticUpdates) { $0.canDownloadByItself = $1 }
        watch(\.automaticallyChecksForUpdates) { if $0.checksByItself != $1 { $0.checksByItself = $1 } }
        watch(\.automaticallyDownloadsUpdates) { if $0.downloadsByItself != $1 { $0.downloadsByItself = $1 } }
    }

    private func watch(_ value: KeyPath<SPUUpdater, Bool>, _ change: @escaping @MainActor (Updates, Bool) -> Void) {
        controller?.updater.publisher(for: value).sink { [weak self] new in
            MainActor.assumeIsolated { if let self { change(self, new) } }
        }.store(in: &watching)
    }

    func check() { controller?.updater.checkForUpdates() }

    func restart() { install() }
}

@MainActor
final class UpdateReminder: NSObject, @MainActor SPUStandardUserDriverDelegate, @MainActor SPUUpdaterDelegate {
    private let remind: (String?) -> Void
    private let ready: (String?, @escaping () -> Void) -> Void

    init(remind: @escaping (String?) -> Void, ready: @escaping (String?, @escaping () -> Void) -> Void) {
        self.remind = remind
        self.ready = ready
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        show(update.displayVersionString, askedByUser: state.userInitiated)
    }

    func standardUserDriverWillFinishUpdateSession() { remind(nil) }

    func updater(_: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        takeOver(item.displayVersionString, isCritical: item.isCriticalUpdate, install: install)
    }

    func updater(_: SPUUpdater, didFinishUpdateCycleFor _: SPUUpdateCheck, error _: (any Error)?) { ready(nil) {} }

    func show(_ version: String, askedByUser: Bool) {
        if !askedByUser { remind(version) }
    }

    func takeOver(_ version: String, isCritical: Bool, install: @escaping () -> Void) -> Bool {
        guard !isCritical else { return false }
        ready(version, install)
        return true
    }
}

struct UpdateMenu: View {
    let model: AppModel

    var body: some View {
        if let version = model.updates.ready {
            Button("Restart to update to Ehki \(version)") { model.updates.restart() }.disabled(model.isInUse)
            Divider()
        } else if let version = model.updates.waiting {
            Button("Update to Ehki \(version)…") { model.updates.check() }
            Divider()
        }
    }
}

struct UpdateOffer: View {
    let model: AppModel
    let isNarrow: Bool

    var body: some View {
        if let version = model.updates.ready {
            button("Restart to update", "Restart to update to Ehki \(version)", version, "arrow.clockwise.circle.fill") { model.updates.restart() }
                .disabled(model.isInUse)
        } else if let version = model.updates.waiting {
            button("Update available", "Update to Ehki \(version)…", version, "arrow.down.circle.fill") { model.updates.check() }
        }
    }

    private func button(
        _ title: LocalizedStringKey, _ full: LocalizedStringKey, _ version: String, _ symbol: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 15)).frame(width: 20)
                if !isNarrow {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.system(size: 13, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        Text("Version \(version)").font(.system(size: 11)).foregroundStyle(Palette.dim)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(Palette.link)
            .background(Palette.wash, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.accent.faded(0.22)))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 6)
        .help(full)
        .accessibilityLabel(full)
    }
}
