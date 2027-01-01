import Combine
import Observation
import Sparkle

@MainActor
@Observable
final class Updates {
    private(set) var canCheck = false
    private(set) var waiting: String?
    var checksByItself = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyChecksForUpdates != checksByItself else { return }
            updater.automaticallyChecksForUpdates = checksByItself
        }
    }

    @ObservationIgnored private(set) lazy var reminder = UpdateReminder { [weak self] in self?.waiting = $0 }
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var watching: Set<AnyCancellable> = []

    func start() {
        guard controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: reminder)
        self.controller = controller
        controller.updater.publisher(for: \.canCheckForUpdates).sink { [weak self] can in
            MainActor.assumeIsolated { self?.canCheck = can }
        }.store(in: &watching)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates).sink { [weak self] checks in
            MainActor.assumeIsolated { if self?.checksByItself != checks { self?.checksByItself = checks } }
        }.store(in: &watching)
    }

    func check() { controller?.updater.checkForUpdates() }
}

@MainActor
final class UpdateReminder: NSObject, @MainActor SPUStandardUserDriverDelegate {
    private let remind: (String?) -> Void

    init(remind: @escaping (String?) -> Void) {
        self.remind = remind
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        show(update.displayVersionString, askedByUser: state.userInitiated)
    }

    func standardUserDriverWillFinishUpdateSession() { remind(nil) }

    func show(_ version: String, askedByUser: Bool) {
        if !askedByUser { remind(version) }
    }
}
