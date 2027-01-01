import Combine
import Observation
import Sparkle

@MainActor
@Observable
final class Updates {
    private(set) var canCheck = false
    var checksByItself = false {
        didSet {
            guard let updater = controller?.updater, updater.automaticallyChecksForUpdates != checksByItself else { return }
            updater.automaticallyChecksForUpdates = checksByItself
        }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var watching: Set<AnyCancellable> = []

    func start() {
        guard controller == nil else { return }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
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
