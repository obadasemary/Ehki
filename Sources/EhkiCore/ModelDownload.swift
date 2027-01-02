import Foundation
import Observation

@MainActor
@Observable
public final class ModelDownload {
    public enum State: Equatable, Sendable {
        case absent(Double)
        case running(Double)
        case installed
    }

    public private(set) var state: State
    public private(set) var trouble: DownloadTrouble?
    @ObservationIgnored public var onInstall: (() -> Void)?
    @ObservationIgnored public var onRunning: ((Bool) -> Void)?
    private let package: ModelPackage
    private let store: ModelStore
    private let stopUsing: @Sendable () async -> Void
    private var work: Task<Void, Never>?
    private var isAway = false
    private var wasCutOff = false

    public init(_ package: ModelPackage, in store: ModelStore, stopUsing: @escaping @Sendable () async -> Void = {}) {
        self.package = package
        self.store = store
        self.stopUsing = stopUsing
        state = Self.state(of: package, in: store)
    }

    public var isInstalled: Bool { state == .installed }

    public func start() {
        guard work == nil, state != .installed else { return }
        trouble = nil
        wasCutOff = false
        state = .running(store.downloadedPart(of: package))
        onRunning?(true)
        work = Task { [self] in
            do {
                try store.keepOutOfBackups()
                try await store.install(package) { [weak self] part in
                    Task { @MainActor in
                        if case .running = self?.state { self?.state = .running(part) }
                    }
                }
            } catch {
                trouble = DownloadTrouble(error)
            }
            work = nil
            state = Self.state(of: package, in: store)
            onRunning?(false)
            if isInstalled { onInstall?() } else { continueIfCutOff() }
        }
    }

    public func pause() {
        guard case .running = state else { return }
        wasCutOff = false
        work?.cancel()
    }

    public func wentAway() {
        isAway = true
        guard case .running = state else { return }
        wasCutOff = true
        work?.cancel()
    }

    public func cameBack() {
        isAway = false
        continueIfCutOff()
    }

    public func remove() {
        guard work == nil else { return }
        trouble = nil
        work = Task {
            await stopUsing()
            do {
                try await store.remove(package)
            } catch {
                trouble = .notRemoved
            }
            work = nil
            state = Self.state(of: package, in: store)
        }
    }

    public func waitUntilDone() async { await work?.value }

    private func continueIfCutOff() {
        if wasCutOff, !isAway, work == nil { start() }
    }

    private static func state(of package: ModelPackage, in store: ModelStore) -> State {
        store.isInstalled(package) ? .installed : .absent(store.downloadedPart(of: package))
    }
}
