import Foundation

public struct HearingWatch: Sendable {
    public enum Change: Equatable, Sendable { case cannotHear, hearsAgain }

    public static let limit = 45.0
    private var playingSince: Double?
    private var isDeaf = false

    public init() {}

    public mutating func update(now: Double, isPlaying: Bool, lastSound: Double?) -> Change? {
        if let lastSound, now - lastSound < 1 {
            playingSince = nil
            defer { isDeaf = false }
            return isDeaf ? .hearsAgain : nil
        }
        guard isPlaying else {
            playingSince = nil
            return nil
        }
        let since = playingSince ?? now
        playingSince = since
        guard !isDeaf, now - since >= Self.limit else { return nil }
        isDeaf = true
        return .cannotHear
    }
}

public struct LiveMeeting: Equatable, Sendable {
    public enum Failure: Equatable, Sendable {
        case diskFull
        case cannotWrite
    }

    public var me = Sound.silence
    public var others = Sound.silence
    public var seconds = 0.0
    public var cannotHearOthers = false
    public var isMicrophoneSilent = false
    public var isPaused = false
    public var failure: Failure?

    public init() {}
}

public final class MeetingRecorder: @unchecked Sendable {
    public static let leastSpace: Int64 = 500_000_000
    private static let beforeDictation = 0.3
    private static let afterDictation = 0.3
    private static let longestMicrophoneSilence = 15.0

    private let queue = DispatchQueue(label: "ehki.meeting.writer", qos: .userInitiated)
    private let lock = NSLock()
    private let log: CaptureLog
    private let tracks: [Track: TrackWriter]
    private let now: @Sendable () -> Double
    private let freeSpace: @Sendable () -> Int64?
    private var origin: Double
    private var pausedAt: Double?
    private var live = LiveMeeting()
    private var watch = HearingWatch()
    private var lastSound: [Track: Double] = [:]
    private var isClosed = false
    private var lastSync: Double
    private var lastLook: Double

    public init(
        files: MeetingFiles, now: @escaping @Sendable () -> Double,
        freeSpace: @escaping @Sendable () -> Int64? = { nil }
    ) throws {
        self.now = now
        self.freeSpace = freeSpace
        let begun = now()
        origin = begun
        lastSync = origin
        lastLook = origin
        lastSound[.me] = origin
        try files.prepare()
        log = try CaptureLog(url: files.log, records: files.records(MeetingFiles.logName))
        tracks = try Dictionary(uniqueKeysWithValues: Track.allCases.map { track in
            try (track, TrackWriter(url: files.sound(track), records: files.records(track.rawValue), origin: begun))
        })
    }

    public var state: LiveMeeting { lock.withLock { live } }

    public func append(_ chunk: Chunk, to track: Track) {
        work { [self] in
            guard pausedAt == nil, chunk.time + Double(chunk.samples.count) / max(1, chunk.rate) > origin else { return }
            if let gap = try tracks[track]!.append(chunk) {
                try log.add(CaptureEvent(.gap, at: gap.start, track: track, length: gap.length))
            }
            if chunk.samples.contains(where: { $0 != 0 }) { lastSound[track] = chunk.time }
            let level = Sound.decibels(Sound.rms(chunk.samples))
            lock.withLock { if track == .me { live.me = level } else { live.others = level } }
        }
    }

    public func add(_ event: CaptureEvent) {
        let time = now()
        work { [self] in
            var event = event
            event.at = (pausedAt ?? time) - origin
            try log.add(event)
        }
    }

    public func dictating(_ isDictating: Bool) {
        let time = now()
        work { [self] in
            let at = max(0, min(time, pausedAt ?? time) - origin)
            guard let writer = tracks[.me] else { return }
            if isDictating {
                writer.silence(from: at - Self.beforeDictation, to: nil)
            } else {
                writer.endSilence(at: at + Self.afterDictation)
            }
            try log.add(CaptureEvent(isDictating ? .dictation : .dictated, at: at, track: .me))
        }
    }

    public func pause(_ note: String? = nil) {
        let time = now()
        work { [self] in
            guard pausedAt == nil else { return }
            for track in Track.allCases {
                if let gap = try tracks[track]!.pause(at: time) {
                    try log.add(CaptureEvent(.gap, at: gap.start, track: track, length: gap.length))
                }
            }
            try log.add(CaptureEvent(.paused, at: time - origin, note: note))
            pausedAt = time
            try sync(time)
            lock.withLock {
                live.isPaused = true
                live.seconds = time - origin
                live.me = Sound.silence
                live.others = Sound.silence
                live.cannotHearOthers = false
                live.isMicrophoneSilent = false
            }
        }
    }

    public func resume() {
        let time = now()
        work { [self] in
            guard let since = pausedAt else { return }
            origin += time - since
            pausedAt = nil
            for writer in tracks.values { writer.restart(from: origin) }
            watch = HearingWatch()
            lastSound = [.me: time]
            lastSync = time
            try log.add(CaptureEvent(.resumed, at: time - origin, length: time - since))
            lock.withLock { live.isPaused = false }
        }
    }

    public func tick(isOtherAppPlaying: Bool) {
        let time = now()
        work { [self] in
            guard pausedAt == nil else { return }
            let change = watch.update(now: time, isPlaying: isOtherAppPlaying, lastSound: lastSound[.others])
            if let change { try log.add(CaptureEvent(change == .cannotHear ? .cannotHear : .hearsAgain, at: time - origin, track: .others)) }
            lock.withLock {
                live.seconds = time - origin
                live.isMicrophoneSilent = time - (lastSound[.me] ?? origin) > Self.longestMicrophoneSilence
                if let change { live.cannotHearOthers = change == .cannotHear }
            }
            if time - lastSync >= 1 { try sync(time) }
            if time - lastLook >= 10 {
                lastLook = time
                if let space = freeSpace(), space < Self.leastSpace { fail(.diskFull) }
            }
        }
    }

    @discardableResult
    public func finish(_ reason: String) -> Double {
        queue.sync {
            guard !isClosed else { return position }
            isClosed = true
            let time = pausedAt ?? now()
            for track in Track.allCases {
                if let gap = try? tracks[track]!.finish(at: time) {
                    try? log.add(CaptureEvent(.gap, at: gap.start, track: track, length: gap.length))
                }
            }
            try? log.add(CaptureEvent(.ended, at: time - origin, note: reason))
            try? log.sync()
            try? log.close()
            lock.withLock { live.seconds = time - origin }
            return time - origin
        }
    }

    public func settle() { queue.sync {} }

    private var position: Double { (pausedAt ?? now()) - origin }

    private func sync(_ time: Double) throws {
        lastSync = time
        for track in tracks.values { try track.sync() }
        try log.sync()
    }

    private func work(_ body: @escaping @Sendable () throws -> Void) {
        queue.async { [self] in
            guard !isClosed, state.failure == nil else { return }
            do { try body() } catch { fail((error as? CocoaError)?.code == .fileWriteOutOfSpace ? .diskFull : .cannotWrite) }
        }
    }

    private func fail(_ failure: LiveMeeting.Failure) {
        lock.withLock { if live.failure == nil { live.failure = failure } }
    }
}
