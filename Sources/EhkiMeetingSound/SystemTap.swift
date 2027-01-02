import AVFAudio
import EhkiMeetings
import CoreAudio
import Foundation

final class SystemTap: @unchecked Sendable {
    private struct Handles {
        var tap = AudioObjectID(kAudioObjectUnknown)
        var aggregate = AudioObjectID(kAudioObjectUnknown)
        var proc: AudioDeviceIOProcID?
        var format: AudioObjectPropertyListenerBlock?
    }

    private let control = DispatchQueue(label: "ehki.meeting.tap", qos: .userInitiated)
    private let buffers = DispatchQueue(label: "ehki.meeting.tap.buffers", qos: .userInteractive)
    private let lock = NSLock()
    private let sink: Sink
    private var handles: Handles?
    private var listeners: [(AudioObjectPropertySelector, AudioObjectPropertyListenerBlock)] = []
    private var status = Opening.waiting
    private var stopped = false
    private var rebuilding = false
    private var lastBuffer: Double?
    private var lastSound: Double?
    private var openedAt = 0.0
    private var playingSince: Double?
    private var silenceLimit = HearingWatch.limit

    init(_ sink: Sink) {
        self.sink = sink
    }

    var opening: Opening { lock.withLock { status } }

    func start() {
        control.async { [self] in
            guard !isStopped else { return }
            listen()
            let began = CMClock.hostSeconds()
            set(.waiting)
            do {
                let probe = try open()
                let took = CMClock.hostSeconds() - began
                openedAt = CMClock.hostSeconds()
                set(took >= 55 ? .unanswered : .open(isAllowed: probe))
                if !probe { sink.event(CaptureEvent(.refused, track: .others, note: "probe")) }
            } catch {
                set(CMClock.hostSeconds() - began >= 55 ? .unanswered : .failed(error.localizedDescription))
                sink.event(CaptureEvent(.interrupted, track: .others, note: "open-failed"))
                rebuild("", report: false)
            }
        }
    }

    func check(isPlaying: Bool, now: Double) {
        control.async { [self] in
            guard !isStopped, !rebuilding, handles != nil else { return }
            guard isPlaying else {
                playingSince = nil
                return
            }
            let since = playingSince ?? now
            playingSince = since
            let (buffer, sound) = lock.withLock { (lastBuffer, lastSound) }
            if sound != nil { silenceLimit = HearingWatch.limit }
            if let buffer, now - max(buffer, since) > 3 {
                rebuild("stalled", report: true)
            } else if now - max(sound ?? 0, since, openedAt) > silenceLimit {
                silenceLimit *= 2
                rebuild("silent", report: true)
            }
        }
    }

    func stop() async {
        lock.withLock { stopped = true }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            let once = Once { done.resume() }
            control.async { [self] in
                close()
                for (selector, block) in listeners {
                    var address = Hardware.address(selector)
                    AudioObjectRemovePropertyListenerBlock(Hardware.system, &address, control, block)
                }
                listeners = []
                once.run()
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) { once.run() }
        }
    }

    private var isStopped: Bool { lock.withLock { stopped } }
    private func set(_ value: Opening) { lock.withLock { status = value } }

    private func listen() {
        for (selector, reason) in [
            (kAudioHardwarePropertyDefaultOutputDevice, "output-changed"), (kAudioHardwarePropertyServiceRestarted, "audio-restarted"),
        ] {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.rebuild(reason, report: true) }
            var address = Hardware.address(selector)
            AudioObjectAddPropertyListenerBlock(Hardware.system, &address, control, block)
            listeners.append((selector, block))
        }
    }

    private func rebuild(_ reason: String, report: Bool) {
        guard !isStopped, !rebuilding else { return }
        rebuilding = true
        if report { sink.event(CaptureEvent(.interrupted, track: .others, note: reason)) }
        close()
        control.asyncAfter(deadline: .now() + 0.25) { [self] in retry() }
    }

    private func retry() {
        guard !isStopped else { return }
        do {
            let probe = try open()
            openedAt = CMClock.hostSeconds()
            set(.open(isAllowed: probe))
            rebuilding = false
            sink.event(CaptureEvent(.recovered, track: .others))
        } catch {
            control.asyncAfter(deadline: .now() + 1) { [self] in retry() }
        }
    }

    private func open() throws -> Bool {
        lock.withLock {
            lastBuffer = nil
            lastSound = nil
        }
        var made = Handles()
        do {
            let own = AudioProcess.all().filter { $0.pid == getpid() }.map(\.object)
            let uuid = UUID()
            let description = CATapDescription(monoGlobalTapButExcludeProcesses: own)
            description.uuid = uuid
            description.name = "Ehki"
            description.isPrivate = true
            description.muteBehavior = .unmuted
            try EhkiMeetingSound.check(AudioHardwareCreateProcessTap(description, &made.tap), "AudioHardwareCreateProcessTap")

            let content: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Ehki",
                kAudioAggregateDeviceUIDKey: "ehki.meeting.\(uuid.uuidString)",
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceTapAutoStartKey: false,
                kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
            ]
            try EhkiMeetingSound.check(
                AudioHardwareCreateAggregateDevice(content as CFDictionary, &made.aggregate), "AudioHardwareCreateAggregateDevice")
            let format = try liveFormat(made)
            try EhkiMeetingSound.check(
                AudioDeviceCreateIOProcIDWithBlock(&made.proc, made.aggregate, buffers) { [weak self] _, input, time, _, _ in
                    guard let self, time.pointee.mFlags.contains(.hostTimeValid) else { return }
                    let at = AVAudioTime.seconds(forHostTime: time.pointee.mHostTime)
                    lock.withLock { self.lastBuffer = at }
                    guard let chunk = Chunk(input, format: format, time: at) else { return }
                    if chunk.samples.contains(where: { $0 != 0 }) { lock.withLock { self.lastSound = at } }
                    sink.sound(.others, chunk)
                }, "AudioDeviceCreateIOProcIDWithBlock")
            try EhkiMeetingSound.check(AudioDeviceStart(made.aggregate, made.proc), "AudioDeviceStart")
            let probe = allowed(made.tap)
            let changed: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, let handles, let now = try? liveFormat(handles),
                      now.mSampleRate != format.mSampleRate || now.mChannelsPerFrame != format.mChannelsPerFrame
                else { return }
                rebuild("format-changed", report: true)
            }
            var tapFormat = Hardware.address(kAudioTapPropertyFormat)
            var streamFormat = Hardware.address(kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeInput)
            AudioObjectAddPropertyListenerBlock(made.tap, &tapFormat, control, changed)
            AudioObjectAddPropertyListenerBlock(made.aggregate, &streamFormat, control, changed)
            made.format = changed
            handles = made
            return probe
        } catch {
            handles = made
            close()
            throw error
        }
    }

    private func liveFormat(_ handles: Handles) throws -> AudioStreamBasicDescription {
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var stream = Hardware.address(kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeInput)
        if AudioObjectGetPropertyData(handles.aggregate, &stream, 0, nil, &size, &format) == noErr, format.mChannelsPerFrame > 0 {
            return format
        }
        var tap = Hardware.address(kAudioTapPropertyFormat)
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try EhkiMeetingSound.check(AudioObjectGetPropertyData(handles.tap, &tap, 0, nil, &size, &format), "kAudioTapPropertyFormat")
        return format
    }

    private func allowed(_ tap: AudioObjectID) -> Bool {
        var address = Hardware.address(kAudioTapPropertyDescription)
        var size = UInt32(MemoryLayout<Unmanaged<CATapDescription>?>.size)
        var current: Unmanaged<CATapDescription>?
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &current) == noErr, let description = current?.takeRetainedValue() else {
            return false
        }
        var pointer = Unmanaged.passUnretained(description)
        return withExtendedLifetime(description) {
            AudioObjectSetPropertyData(tap, &address, 0, nil, UInt32(MemoryLayout<Unmanaged<CATapDescription>>.size), &pointer) == noErr
        }
    }

    private func close() {
        guard let old = handles else { return }
        handles = nil
        if let changed = old.format {
            var tapFormat = Hardware.address(kAudioTapPropertyFormat)
            var streamFormat = Hardware.address(kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeInput)
            AudioObjectRemovePropertyListenerBlock(old.tap, &tapFormat, control, changed)
            AudioObjectRemovePropertyListenerBlock(old.aggregate, &streamFormat, control, changed)
        }
        if let proc = old.proc {
            AudioDeviceStop(old.aggregate, proc)
            AudioDeviceDestroyIOProcID(old.aggregate, proc)
        }
        if old.aggregate != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(old.aggregate) }
        if old.tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(old.tap) }
    }
}

final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var work: (() -> Void)?
    init(_ work: @escaping () -> Void) { self.work = work }

    func run() {
        let ready = lock.withLock {
            defer { work = nil }
            return work
        }
        ready?()
    }
}
