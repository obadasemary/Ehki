import EhkiCore
import Foundation
import Synchronization

public actor CohereInApp: SpeechEngine, CohereListening {
    private struct Front {
        var isAway = false
        var trips = 0
    }

    private final class Stop: Sendable {
        private let isAsked = Mutex(false)
        var isSet: Bool { isAsked.withLock { $0 } }
        func set() { isAsked.withLock { $0 = true } }
    }

    private final class Place: Sendable {
        private let front = Mutex(Front())

        var trip: Int? { front.withLock { $0.isAway ? nil : $0.trips } }

        func leave() {
            front.withLock {
                $0.isAway = true
                $0.trips += 1
            }
        }

        func comeBack() { front.withLock { $0.isAway = false } }
    }

    private nonisolated let thread = SpeechThread()
    private nonisolated let place = Place()
    private let file: URL
    private let idleLimit: Duration
    private let load: @Sendable (URL) -> (any SpeechModeling)?
    private var model: (any SpeechModeling)?
    private var idle: Task<Void, Never>?
    private var uses = 0
    private var isUnwanted = false

    public nonisolated var unownedExecutor: UnownedSerialExecutor { thread.asUnownedSerialExecutor() }

    public init(file: URL, idleLimit: Duration = .seconds(60), load: @escaping @Sendable (URL) -> (any SpeechModeling)?) {
        self.file = file
        self.idleLimit = idleLimit
        self.load = load
    }

    public var isLoaded: Bool { model != nil }

    public func prepare() async throws {
        _ = try loaded()
        scheduleRelease()
    }

    public func transcribe(_ samples: [Float], language: SpokenLanguage) async throws -> String {
        try await write(samples, language: language)
    }

    public func hear(_ samples: [Float], language: SpokenLanguage) async throws -> HeardSpeech {
        defer { scheduleRelease() }
        let samples = samples.map(Audio.safe)
        for _ in 0..<2 {
            try Task.checkCancellation()
            let model = try loaded()
            guard let trip = place.trip else { break }
            let stop = Stop()
            let heard = await withTaskCancellationHandler {
                model.hear(samples, language: language) { [place] in stop.isSet || place.trip != trip }
            } onCancel: {
                stop.set()
            }
            try Task.checkCancellation()
            if let heard { return heard }
            release()
        }
        throw EngineError.serverStopped
    }

    public func keepRunning<Result: Sendable>(_ work: @Sendable () async throws -> Result) async rethrows -> Result {
        uses += 1
        idle?.cancel()
        defer {
            uses -= 1
            scheduleRelease()
        }
        return try await work()
    }

    public nonisolated func leaveFront() { place.leave() }

    public nonisolated func comeToFront() { place.comeBack() }

    public nonisolated func releaseBeforeExit(waitingUpTo seconds: Double = 3) {
        place.leave()
        thread.run(waitingUpTo: seconds) { self.assumeIsolated { $0.release() } }
    }

    public func releaseWhenUnused() {
        if uses == 0 { release() } else { isUnwanted = true }
    }

    public func release() {
        isUnwanted = false
        idle?.cancel()
        model = nil
    }

    private func loaded() throws -> any SpeechModeling {
        guard place.trip != nil else { throw EngineError.serverStopped }
        if let model { return model }
        guard FileManager.default.fileExists(atPath: file.path) else { throw EngineError.modelMissing }
        guard let new = load(file) else { throw EngineError.cannotLoad(file.lastPathComponent) }
        new.warmUp()
        model = new
        return new
    }

    private func scheduleRelease() {
        idle?.cancel()
        guard uses == 0, model != nil else { return }
        if isUnwanted { return release() }
        idle = Task { [idleLimit, weak self] in
            try? await Task.sleep(for: idleLimit)
            guard !Task.isCancelled else { return }
            await self?.releaseIfIdle()
        }
    }

    private func releaseIfIdle() {
        if uses == 0 { release() }
    }
}
