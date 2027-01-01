@preconcurrency import AVFoundation
import EhkiCore
import OSLog

enum MicrophoneError: Error {
    case unavailable
    case silent
}

final class MicrophoneRecorder: NSObject, Recording, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let control = DispatchQueue(label: "ehki.microphone", qos: .userInteractive)
    private let buffers = DispatchQueue(label: "ehki.microphone.buffers", qos: .userInteractive)
    private let device: @Sendable () async -> String?
    private let level: @Sendable (Float) -> Void
    private let keepsSound: Bool
    private let log = Logger(subsystem: "app.ehki", category: "microphone")
    private var session: AVCaptureSession?
    private var samples: [Float] = []
    private var firstBuffer: CheckedContinuation<Void, Error>?
    private var observers: [any NSObjectProtocol] = []
    private var lastSound = DispatchTime.now()
    private var isInterrupted = false
    private var waiting: AsyncStream<Void>.Continuation?
    private static let longestSilence = 3.0

    init(keepsSound: Bool = true, device: @escaping @Sendable () async -> String?, level: @escaping @Sendable (Float) -> Void) {
        self.keepsSound = keepsSound
        self.device = device
        self.level = level
    }

    static var devices: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
    }

    func start() async throws {
        let wanted = await device()
        let began = ContinuousClock.now
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            control.async { [self] in
                do {
                    let session = try makeSession(wanted)
                    buffers.sync {
                        samples = []
                        firstBuffer = continuation
                        isInterrupted = false
                        lastSound = .now()
                    }
                    self.session = session
                    watch(session)
                    session.startRunning()
                    control.asyncAfter(deadline: .now() + 3) { [self] in
                        guard self.session === session, let waiting = buffers.sync(execute: { firstBuffer }) else { return }
                        release()
                        buffers.sync { firstBuffer = nil }
                        waiting.resume(throwing: MicrophoneError.silent)
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        log.info("first sound after \(began.duration(to: .now).description, privacy: .public)")
    }

    func stop() async -> [Float] {
        try? await Task.sleep(for: .milliseconds(150))
        return await withCheckedContinuation { continuation in
            control.async { [self] in
                release()
                buffers.async { [self] in
                    continuation.resume(returning: samples)
                    samples = []
                }
            }
        }
    }

    func untilInterrupted() async {
        let (interruptions, interruption) = AsyncStream.makeStream(of: Void.self)
        buffers.async { [self] in
            if isInterrupted { interruption.yield() } else { waiting = interruption }
        }
        for await _ in interruptions { return }
    }

    private func release() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        session?.stopRunning()
        session = nil
    }

    private func watch(_ session: AVCaptureSession) {
        let device = (session.inputs.first as? AVCaptureDeviceInput)?.device
        let signals: [(Notification.Name, Any?)] = [
            (AVCaptureSession.runtimeErrorNotification, session), (AVCaptureSession.wasInterruptedNotification, session),
            (AVCaptureDevice.wasDisconnectedNotification, device),
        ]
        observers = signals.map { name, object in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: nil) { [weak self] _ in
                self?.interrupt(name.rawValue)
            }
        }
        checkSound(of: session)
    }

    private func checkSound(of session: AVCaptureSession) {
        control.asyncAfter(deadline: .now() + 1) { [weak self, weak session] in
            guard let self, let session, self.session === session else { return }
            if buffers.sync(execute: { self.lastSound + Self.longestSilence < .now() }) {
                interrupt("no sound")
            } else {
                checkSound(of: session)
            }
        }
    }

    private func interrupt(_ reason: String) {
        log.notice("interrupted: \(reason, privacy: .public)")
        buffers.async { [self] in
            isInterrupted = true
            waiting?.yield()
            waiting = nil
        }
    }

    private func makeSession(_ wanted: String?) throws -> AVCaptureSession {
        let chosen = wanted.flatMap { id in Self.devices.first { $0.uniqueID == id } }
        guard let device = chosen ?? AVCaptureDevice.default(for: .audio) else { throw MicrophoneError.unavailable }
        let session = AVCaptureSession()
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Audio.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: buffers)
        guard session.canAddInput(input), session.canAddOutput(output) else { throw MicrophoneError.unavailable }
        session.addInput(input)
        session.addOutput(output)
        return session
    }

    func captureOutput(_: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from _: AVCaptureConnection) {
        guard let block = CMSampleBufferGetDataBuffer(buffer) else { return }
        let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
        guard count > 0 else { return }
        var piece = [Float](repeating: 0, count: count)
        guard CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: &piece) == noErr
        else { return }
        lastSound = .now()
        if keepsSound { samples += piece }
        firstBuffer?.resume()
        firstBuffer = nil
        let power = (piece.reduce(0) { $0 + $1 * $1 } / Float(count)).squareRoot()
        level(power)
    }
}
