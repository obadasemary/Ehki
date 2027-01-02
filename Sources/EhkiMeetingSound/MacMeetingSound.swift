import AVFoundation
import EhkiMeetings
import Foundation

public struct MacMeetingSound: CaptureSource {
    public init() {}

    public func now() -> Double { CMClock.hostSeconds() }

    public func open(microphone: String?, _ sink: Sink) -> any Capturing { MacCapture(microphone: microphone, sink) }

    public func usesHeadphones() -> Bool? { OutputRoute.usesHeadphones() }

    public func playTestSound() async {
        let player = Process()
        player.executableURL = URL(filePath: "/usr/bin/afplay")
        player.arguments = ["/System/Library/Sounds/Glass.aiff"]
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
    private let sink: Sink
    private let queue = DispatchQueue(label: "ehki.meeting.watch", qos: .utility)
    private let timer: DispatchSourceTimer
    private var isTapStarted = false
    private var heardAt: Double?
    private let began = CMClock.hostSeconds()

    init(microphone id: String?, _ sink: Sink) {
        self.sink = sink
        microphone = MicrophoneInput(sink, chosen: id)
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
        let isPlaying = AudioProcess.all().contains { $0.pid != getpid() && $0.isPlaying }
        sink.tick(isPlaying)
        if !isTapStarted {
            guard heardAt.map({ now - $0 >= 1 }) ?? (now - began > 8) else { return }
            isTapStarted = true
            tap.start()
            return
        }
        guard case .open = tap.opening else { return }
        tap.check(isPlaying: isPlaying, now: now)
    }
}
