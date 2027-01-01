import AVFoundation
import CaptureKit
import Foundation

public struct MacBackend: Backend {
    public init() {}

    public func now() -> Double { CMClock.hostSeconds() }

    public func askMicrophone() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
        default: false
        }
    }

    public func open(_ sink: Sink) -> any Capturing { MacCapture(sink) }

    public func activity() -> Activity {
        let others = AudioProcess.all().filter { $0.pid != getpid() }
        return Activity(
            holders: Set(others.filter(\.listening).map(\.bundle)).sorted(), playing: Set(others.filter(\.playing).map(\.bundle)).sorted())
    }

    public func route() -> Route? {
        OutputRoute.current().map { Route(headphones: $0.headphones, kind: $0.kind) }
    }

    public func playTestSound(_ url: URL) async {
        let player = Process()
        player.executableURL = URL(filePath: "/usr/bin/afplay")
        player.arguments = [url.path]
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            player.terminationHandler = { _ in done.resume() }
            do { try player.run() } catch {
                player.terminationHandler = nil
                done.resume()
            }
        }
    }
}

private final class MacCapture: Capturing, @unchecked Sendable {
    private let microphone: MicrophoneInput
    private let tap: SystemTap
    private let queue = DispatchQueue(label: "capture-check.watch", qos: .utility)
    private let timer: DispatchSourceTimer
    private var tapStarted = false
    private var heardAt: Double?
    private let began = CMClock.hostSeconds()

    init(_ sink: Sink) {
        microphone = MicrophoneInput(sink)
        tap = SystemTap(sink)
        timer = DispatchSource.makeTimerSource(queue: queue)
        microphone.start()
        timer.schedule(deadline: .now() + 0.25, repeating: 0.5)
        timer.setEventHandler { [weak self] in self?.look() }
        timer.resume()
    }

    func opening() -> Opening { tap.opening }

    func stop() async {
        timer.cancel()
        async let first: Void = microphone.stop()
        async let second: Void = tap.stop()
        _ = await (first, second)
    }

    private func look() {
        let now = CMClock.hostSeconds()
        microphone.check(now: now)
        if microphone.hasSound, heardAt == nil { heardAt = now }
        if !tapStarted {
            guard heardAt.map({ now - $0 >= 1 }) ?? (now - began > 8) else { return }
            tapStarted = true
            tap.start { CMClock.hostSeconds() }
            return
        }
        guard case .open = tap.opening else { return }
        let playing = AudioProcess.all().contains { $0.pid != getpid() && $0.playing }
        tap.check(playing: playing, now: now)
    }
}
