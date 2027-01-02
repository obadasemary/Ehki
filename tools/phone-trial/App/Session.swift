import AVFoundation
import UIKit

final class Session: ObservableObject {
    @Published var running = false
    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "trial.session", qos: .userInitiated)
    private let listener = TinyListener(.tiny)
    private let lock = NSLock()
    private var buffers = 0
    private var gap = 0.0
    private var lastBuffer = Date()
    private var away: Date?
    private var listening = false
    private var heard = 0
    private var converter: AVAudioConverter?
    private var timer: DispatchSourceTimer?
    private var watchers: [NSObjectProtocol] = []
    private let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

    @MainActor
    func start() {
        guard !running else { return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
            try audio.setActive(true)
            let format = engine.inputNode.outputFormat(forBus: 0)
            converter = AVAudioConverter(from: format, to: mono)
            lastBuffer = Date()
            engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in self?.take(buffer) }
            try engine.start()
        } catch {
            Journal.shared.add("session failed to start \(error)")
            return
        }
        running = true
        Journal.shared.add("session start " + Memory.read().line)
        let center = NotificationCenter.default
        watchers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.away = Date()
                Journal.shared.add("session in background")
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
                Journal.shared.add("session in front again after \(self?.awaySeconds ?? 0)s " + (self?.health ?? ""))
                self?.away = nil
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
                Journal.shared.add("session interruption type=\(note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 99)")
            },
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in
                Journal.shared.add("session audio route changed")
            },
        ]
        Signal.listen(Signal.begin) { [weak self] in self?.begin() }
        Signal.listen(Signal.end) { [weak self] in self?.end() }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 2)
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.tick() } }
        timer.resume()
        self.timer = timer
        let listener = listener
        Task { try? await listener.begin() }
    }

    @MainActor
    func stop() {
        guard running else { return }
        running = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        timer?.cancel()
        timer = nil
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        Store.remove("session")
        Store.remove("handoff")
        Journal.shared.add("session stop " + health)
        let listener = listener
        Task { await listener.unload() }
    }

    private var awaySeconds: Int { away.map { Int(Date().timeIntervalSince($0)) } ?? 0 }

    private var health: String {
        lock.lock()
        defer { lock.unlock() }
        return String(format: "buffers=%d longestGap=%.2fs", buffers, gap)
    }

    @MainActor
    private func tick() {
        Store.set("session", "\(awaySeconds) \(Date().timeIntervalSince1970)")
        Journal.shared.note("session background=\(awaySeconds)s \(health) " + Memory.read().line)
        try? Journal.report().write(to: URL.documentsDirectory.appending(path: "report.txt"), atomically: true, encoding: .utf8)
        if awaySeconds > 1200 { stop() }
    }

    private func take(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        gap = max(gap, Date().timeIntervalSince(lastBuffer))
        lastBuffer = Date()
        buffers += 1
        let wanted = listening
        lock.unlock()
        guard wanted, let converter else { return }
        let room = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / buffer.format.sampleRate) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: room) else { return }
        var given = false
        converter.convert(to: output, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        let samples = Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
        heard += samples.count
        listener.push(samples)
    }

    private func begin() {
        guard running else { return }
        Journal.shared.add("session listen background=\(awaySeconds)s " + health)
        heard = 0
        let listener = listener
        Task {
            try? await listener.begin()
            await MainActor.run { self.setListening(true) }
        }
    }

    private func setListening(_ value: Bool) {
        lock.lock()
        listening = value
        lock.unlock()
    }

    private func end() {
        guard running else { return }
        setListening(false)
        let began = Date()
        let listener = listener
        Task {
            let text = (try? await listener.finish()) ?? ""
            Store.set("handoff", text)
            Signal.post(Signal.ready)
            Journal.shared.add(String(format: "session answered ms=%.0f seconds=%.1f chars=%d background=%ds ", Date().timeIntervalSince(began) * 1000, Double(heard) / 16000, text.count, awaySeconds) + Memory.read().line)
            try? await Task.sleep(for: .seconds(10))
            Store.remove("handoff")
        }
    }
}
