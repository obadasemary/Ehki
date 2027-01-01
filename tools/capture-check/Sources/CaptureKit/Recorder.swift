import Foundation

public struct HearingWatch: Sendable {
    public enum Change: Equatable, Sendable { case cannotHear, hearsAgain }

    public static let limit = 45.0
    private var playingSince: Double?
    private var deaf = false

    public init() {}

    public mutating func update(now: Double, playing: Bool, lastSound: Double?) -> Change? {
        if let lastSound, now - lastSound < 1 {
            playingSince = nil
            defer { deaf = false }
            return deaf ? .hearsAgain : nil
        }
        guard playing else {
            playingSince = nil
            return nil
        }
        let since = playingSince ?? now
        playingSince = since
        guard !deaf, now - since >= Self.limit else { return nil }
        deaf = true
        return .cannotHear
    }
}

public struct Live: Equatable, Sendable {
    public var me: Float = Audio.silence
    public var others: Float = Audio.silence
    public var seconds = 0.0
    public var cannotHear = false
    public var failure: String?

    public init() {}
}

public final class Recorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "capture-check.writer", qos: .userInitiated)
    private let lock = NSLock()
    private let journal: Journal
    private let tracks: [Track: TrackWriter]
    private let now: @Sendable () -> Double
    private let origin: Double
    private var live = Live()
    private var watch = HearingWatch()
    private var lastSound: Double?
    private var lastActivity: Activity?
    private var lastRoute: Route?
    private var channels: [Track: (count: Int, rate: Double)] = [:]
    private var closed = false
    private var lastSync: Double
    public let session: Session

    public init(session: Session, now: @escaping @Sendable () -> Double) throws {
        self.session = session
        self.now = now
        origin = now()
        lastSync = origin
        journal = try Journal(url: session.journal)
        tracks = try [
            .me: TrackWriter(url: session.track(.me), origin: origin),
            .others: TrackWriter(url: session.track(.others), origin: origin),
        ]
    }

    public var elapsed: Double { now() - origin }
    public var state: Live { lock.withLock { live } }

    public func append(_ chunk: Chunk, to track: Track) {
        queue.async { [self] in
            guard !closed, state.failure == nil else { return }
            do {
                if let gap = try tracks[track]!.append(chunk) {
                    var event = Event(.gap, at: gap.end, track: track)
                    event.gap = gap
                    try journal.add(event)
                }
                if !chunk.channelLevels.isEmpty, channels[track]?.count != chunk.channelLevels.count || channels[track]?.rate != chunk.rate {
                    channels[track] = (chunk.channelLevels.count, chunk.rate)
                    var event = Event(.format, at: chunk.time - origin, track: track)
                    event.rate = chunk.rate
                    event.levels = chunk.channelLevels
                    try journal.add(event)
                }
                let level = Audio.decibels(Audio.rms(chunk.samples))
                if track == .others, chunk.samples.contains(where: { $0 != 0 }) { lastSound = chunk.time }
                lock.withLock { if track == .me { live.me = level } else { live.others = level } }
            } catch {
                fail(error)
            }
        }
    }

    public func add(_ event: Event) {
        queue.async { [self] in
            guard !closed else { return }
            var event = event
            if event.at == 0 { event.at = now() - origin }
            do { try journal.add(event) } catch { fail(error) }
        }
    }

    public func tick(activity: Activity, route: Route?) {
        queue.async { [self] in
            guard !closed, state.failure == nil else { return }
            let time = now()
            let at = time - origin
            do {
                if activity != lastActivity {
                    lastActivity = activity
                    var event = Event(.activity, at: at)
                    event.activity = activity
                    try journal.add(event)
                }
                if let route, route != lastRoute {
                    lastRoute = route
                    var event = Event(.route, at: at)
                    event.route = route
                    try journal.add(event)
                }
                let change = watch.update(now: time, playing: !activity.playing.isEmpty, lastSound: lastSound)
                if let change { try journal.add(Event(change == .cannotHear ? .cannotHear : .hearsAgain, at: at, track: .others)) }
                lock.withLock {
                    live.seconds = at
                    if let change { live.cannotHear = change == .cannotHear }
                }
                if time - lastSync >= 1 {
                    lastSync = time
                    for track in tracks.values { try track.sync() }
                    try journal.sync()
                }
            } catch {
                fail(error)
            }
        }
    }

    public func finish(_ reason: String) throws {
        try queue.sync {
            guard !closed else { return }
            closed = true
            let time = now()
            for track in Track.allCases {
                let writer = tracks[track]!
                if let gap = try writer.finish(at: time) {
                    var event = Event(.gap, at: gap.end, track: track)
                    event.gap = gap
                    try journal.add(event)
                }
                var event = Event(.ended, at: time - origin, track: track, note: reason)
                event.rate = writer.runSeconds > 0 ? Double(writer.corrections) / Audio.rate / writer.runSeconds * 1_000_000 : 0
                try journal.add(event)
            }
            try journal.sync()
            try journal.close()
        }
    }

    public func settle() { queue.sync {} }

    private func fail(_ error: Error) {
        lock.withLock { if live.failure == nil { live.failure = error.localizedDescription } }
    }
}
