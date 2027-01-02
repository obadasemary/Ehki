import AVFoundation
import EhkiCore
import Synchronization

protocol PhoneRecording: Recording {
    var loudness: Float { get }
    var seconds: Double { get }
}

#if targetEnvironment(simulator)
final class PhoneRecorder: PhoneRecording {
    private struct Inside {
        var samples: [Float] = []
        var loudness: Float = 0
        var feeding: Task<Void, Never>?
    }

    private let inside = Mutex(Inside())

    var loudness: Float { inside.withLock { $0.loudness } }
    var seconds: Double { inside.withLock { Double($0.samples.count) / Double(Audio.sampleRate) } }

    func start() async throws {
        let feeding = Task { [weak self] in
            let clip = Clip()
            while !Task.isCancelled {
                self?.take(clip.read(Audio.sampleRate / 20))
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        inside.withLock { $0 = Inside(feeding: feeding) }
    }

    private func take(_ samples: [Float]) {
        inside.withLock {
            $0.samples += samples
            $0.loudness = Loudness.of(samples)
        }
    }

    func stop() async -> [Float] {
        inside.withLock { inside in
            inside.feeding?.cancel()
            defer { inside = Inside() }
            return inside.samples
        }
    }
}
#else
final class PhoneRecorder: PhoneRecording, @unchecked Sendable {
    struct NoMicrophone: Error {}

    private struct Inside {
        var samples: [Float] = []
        var loudness: Float = 0
        var ended: AsyncStream<Void>.Continuation?
    }

    private let inside = Mutex(Inside())
    private let queue = DispatchQueue(label: "ehki.recorder", qos: .userInitiated)
    private var engine: AVAudioEngine?
    private var watchers: [any NSObjectProtocol] = []

    var loudness: Float { inside.withLock { $0.loudness } }
    var seconds: Double { inside.withLock { Double($0.samples.count) / Double(Audio.sampleRate) } }

    func start() async throws {
        guard AVAudioApplication.shared.recordPermission == .granted else { throw NoMicrophone() }
        try await withCheckedThrowingContinuation { (answer: CheckedContinuation<Void, any Error>) in
            queue.async { answer.resume(with: Result { try self.open() }) }
        }
    }

    private func open() throws {
        close()
        inside.withLock {
            $0.samples = []
            $0.loudness = 0
        }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default)
        try session.setActive(true)
        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(Audio.sampleRate), channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: format, to: mono)
        else { throw NoMicrophone() }
        engine.inputNode.installTap(onBus: 0, bufferSize: 4_096, format: format) { [weak self] buffer, _ in
            self?.take(buffer, converter, mono)
        }
        do {
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
        self.engine = engine
        let center = NotificationCenter.default
        watchers = [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange].map { name in
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.inside.withLock { _ = $0.ended?.yield() } }
        }
    }

    private func take(_ buffer: AVAudioPCMBuffer, _ converter: AVAudioConverter, _ mono: AVAudioFormat) {
        let size = AVAudioFrameCount(Double(buffer.frameLength) * mono.sampleRate / buffer.format.sampleRate) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: size) else { return }
        nonisolated(unsafe) var input: AVAudioPCMBuffer? = buffer
        converter.convert(to: output, error: nil) { _, status in
            defer { input = nil }
            status.pointee = input == nil ? .noDataNow : .haveData
            return input
        }
        guard let data = output.floatChannelData?[0], output.frameLength > 0 else { return }
        let samples = Array(UnsafeBufferPointer(start: data, count: Int(output.frameLength)))
        inside.withLock {
            $0.samples += samples
            $0.loudness = Loudness.of(samples)
        }
    }

    private func close() {
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func stop() async -> [Float] {
        await withCheckedContinuation { answer in
            queue.async {
                self.close()
                answer.resume(returning: self.inside.withLock { inside in
                    defer { inside = Inside() }
                    return inside.samples
                })
            }
        }
    }

    func untilInterrupted() async {
        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        inside.withLock { $0.ended = end }
        for await _ in ends { return }
    }
}
#endif

enum Loudness {
    static func of(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        return min(1, (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot() * 6)
    }
}
