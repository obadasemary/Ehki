import AVFoundation
import EhkiMeetings
import CoreAudio

extension CMClock {
    static func hostSeconds() -> Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }
}

final class MicrophoneInput: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let control = DispatchQueue(label: "ehki.meeting.microphone", qos: .userInitiated)
    private let buffers = DispatchQueue(label: "ehki.meeting.microphone.buffers", qos: .userInteractive)
    private let lock = NSLock()
    private let sink: Sink
    private let chosen: String?
    private var session: AVCaptureSession?
    private var source: AVCaptureSession?
    private var device: String?
    private var listener: AudioObjectPropertyListenerBlock?
    private var observers: [NSObjectProtocol] = []
    private var stopped = false
    private var broken = false
    private var clockMissing = false
    private var lastBuffer: Double?
    private var started = 0.0

    init(_ sink: Sink, chosen: String?) {
        self.sink = sink
        self.chosen = chosen
    }

    private var wanted: AVCaptureDevice? {
        let found = chosen.flatMap { AVCaptureDevice(uniqueID: $0) }
        return found.flatMap { $0.isConnected ? $0 : nil } ?? AVCaptureDevice.default(for: .audio)
    }

    var hasSound: Bool { lock.withLock { lastBuffer != nil } }

    func start() {
        control.async { [self] in
            let changed: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.followDefault() }
            var address = Hardware.address(kAudioHardwarePropertyDefaultInputDevice)
            AudioObjectAddPropertyListenerBlock(Hardware.system, &address, control, changed)
            listener = changed
            for name in [AVCaptureSession.runtimeErrorNotification, AVCaptureDevice.wasDisconnectedNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                    self?.failed(note)
                })
            }
            observers.append(NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasConnectedNotification, object: nil, queue: nil) { [weak self] _ in
                self?.control.async { self?.followDefault() }
            })
            open()
        }
    }

    func check(now: Double) {
        control.async { [self] in
            guard !stopped, !broken else { return }
            let last = lock.withLock { lastBuffer } ?? 0
            if now - max(last, started) > 3 { rebuild("stalled") }
        }
    }

    func stop() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = Once { done.resume() }
            control.async { [self] in
                stopped = true
                session?.stopRunning()
                session = nil
                observers.forEach(NotificationCenter.default.removeObserver)
                observers = []
                if let listener {
                    var address = Hardware.address(kAudioHardwarePropertyDefaultInputDevice)
                    AudioObjectRemovePropertyListenerBlock(Hardware.system, &address, control, listener)
                }
                listener = nil
                buffers.async { once.run() }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) { once.run() }
        }
    }

    private func followDefault() {
        guard !stopped, !broken, wanted?.uniqueID != device else { return }
        rebuild("input-changed")
    }

    private func failed(_ note: Notification) {
        let failing = note.object as AnyObject?
        control.async { [self] in
            guard !stopped, !broken else { return }
            let ours = failing === session || (failing as? AVCaptureDevice)?.uniqueID == device
            if ours { rebuild("device-lost") }
        }
    }

    private func rebuild(_ reason: String) {
        broken = true
        sink.event(CaptureEvent(.interrupted, track: .me, note: reason))
        session?.stopRunning()
        session = nil
        control.asyncAfter(deadline: .now() + 0.25) { [self] in open() }
    }

    private func open() {
        guard !stopped else { return }
        do {
            guard let microphone = wanted else { throw AudioError(call: "AVCaptureDevice", status: 0) }
            let next = AVCaptureSession()
            let input = try AVCaptureDeviceInput(device: microphone)
            let output = AVCaptureAudioDataOutput()
            output.audioSettings = nil
            output.setSampleBufferDelegate(self, queue: buffers)
            guard next.canAddInput(input), next.canAddOutput(output) else { throw AudioError(call: "AVCaptureSession", status: 0) }
            next.addInput(input)
            next.addOutput(output)
            device = microphone.uniqueID
            lock.withLock {
                lastBuffer = nil
                source = next
            }
            session = next
            next.startRunning()
            started = CMClock.hostSeconds()
            guard next.isRunning else { throw AudioError(call: "startRunning", status: 0) }
            sink.event(CaptureEvent(.microphone, track: .me))
            if !broken { return }
            waitForSound(next)
        } catch {
            if !broken {
                broken = true
                sink.event(CaptureEvent(.interrupted, track: .me, note: "open-failed"))
            }
            session = nil
            control.asyncAfter(deadline: .now() + 1) { [self] in open() }
        }
    }

    private func waitForSound(_ expected: AVCaptureSession) {
        guard !stopped, session === expected else { return }
        if hasSound {
            broken = false
            sink.event(CaptureEvent(.recovered, track: .me))
            followDefault()
        } else if CMClock.hostSeconds() - started > 3 {
            expected.stopRunning()
            session = nil
            control.asyncAfter(deadline: .now() + 0.5) { [self] in open() }
        } else {
            control.asyncAfter(deadline: .now() + 0.1) { [self] in waitForSound(expected) }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let description = CMSampleBufferGetFormatDescription(buffer),
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee
        else { return }
        let stamp = CMSampleBufferGetPresentationTimeStamp(buffer)
        let clock = lock.withLock { source }?.synchronizationClock
        if clock == nil, !clockMissing {
            clockMissing = true
            sink.event(CaptureEvent(.dropped, track: .me, note: "no-clock"))
        }
        let time = clock.map { CMSyncConvertTime(stamp, from: $0, to: CMClockGetHostTimeClock()).seconds } ?? stamp.seconds
        var needed = 0
        CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            buffer, bufferListSizeNeededOut: &needed, bufferListOut: nil, bufferListSize: 0, blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil)
        guard needed > 0 else { return }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: needed, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        let list = memory.assumingMemoryBound(to: AudioBufferList.self)
        var block: CMBlockBuffer?
        guard CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            buffer, bufferListSizeNeededOut: nil, bufferListOut: list, bufferListSize: needed, blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil, flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment, blockBufferOut: &block) == noErr
        else { return }
        withExtendedLifetime(block) {
            guard let chunk = Chunk(list, format: format, time: time) else {
                sink.event(CaptureEvent(.dropped, track: .me, note: "format"))
                return
            }
            lock.withLock { lastBuffer = CMClock.hostSeconds() }
            sink.sound(.me, chunk)
        }
    }
}
