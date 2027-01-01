import EhkiCore
import Foundation
import Observation

@MainActor
@Observable
final class MicrophoneCheck {
    enum State: Equatable {
        case off
        case starting
        case on
        case failed
    }

    static let barCount = 28
    private(set) var state = State.off
    private(set) var levels = [Float](repeating: 0, count: barCount)
    private(set) var hasHeard = false
    private let makeRecorder: Place.MakeRecorder
    private var run = 0

    init(makeRecorder: @escaping Place.MakeRecorder) {
        self.makeRecorder = makeRecorder
    }

    func listen(to device: String?) async {
        run += 1
        let run = run
        state = .starting
        hasHeard = false
        levels = [Float](repeating: 0, count: Self.barCount)
        let recorder = makeRecorder({ device }, { [weak self] level in Task { @MainActor in self?.receive(level, run: run) } })
        do {
            try await recorder.start()
            if self.run == run, !Task.isCancelled { state = .on }
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            _ = await recorder.stop()
            if self.run == run { state = .off }
        } catch {
            if self.run == run { state = Task.isCancelled ? .off : .failed }
        }
    }

    func receive(_ level: Float, run: Int) {
        guard self.run == run else { return }
        levels.removeFirst()
        levels.append(level)
        if level.loudness > 0.35 { hasHeard = true }
    }
}

extension Float {
    var loudness: Float { Swift.max(0, Swift.min(1, (20 * log10(Swift.max(self, 1e-5)) + 55) / 40)) }
}
