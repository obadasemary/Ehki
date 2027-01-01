import Foundation

public struct Take: Codable, Equatable, Sendable {
    public var number: Int
    public var headphones: Bool
    public var microphone: Microphone?
    public var sentences: Int
    public var held: Bool
    public var holders: [String]
    public var speech: Float
    public var noise: Float
    public var gain: Float
    public var hits: Int?
}

public struct Change: Codable, Equatable, Sendable {
    public var track: Track
    public var reason: String
    public var seconds: Double?

    static let reasons: Set = ["input-changed", "output-changed", "device-lost", "format-changed", "audio-restarted"]
    public var isDevice: Bool { Self.reasons.contains(reason) }
}

public struct Outcome: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var mode: Mode
    public var app: CallApp?
    public var started: Date
    public var seconds: Double
    public var finished: Bool
    public var takes: [Take]
    public var changes: [Change]
    public var myLoss: Double
    public var myLongestLoss: Double
    public var othersLoss: Double
    public var othersLongestLoss: Double
    public var mySilence: Double
    public var playingSeconds: Double
    public var heardSeconds: Double
    public var deadBlocks: Int
    public var deafAfter: Double?
    public var channels: [Int]
    public var myDrift: Double?
    public var othersDrift: Double?
    public var echoSpeakers: Echo?
    public var echoHeadphones: Echo?
}

public struct Analysis {
    static let step = 0.1
    static let target: Float = -23
    private let session: Session
    private let events: [Event]
    private let me: WaveReader
    private let others: WaveReader

    public init(_ session: Session) throws {
        self.session = session
        events = try Journal.read(session.journal).sorted { $0.at < $1.at }
        me = try WaveReader(url: session.track(.me))
        others = try WaveReader(url: session.track(.others))
    }

    public func run(listener: (any Listening)?) async throws -> Outcome {
        let seconds = Double(max(me.frames, others.frames)) / Audio.rate
        let mine = try levels(me)
        let theirs = try levels(others)
        let gaps = Dictionary(grouping: events.filter { $0.kind == .gap }) { $0.track! }.mapValues { $0.compactMap(\.gap) }
        let changes = changes()
        let myGaps = (gaps[.me] ?? []).filter { lost($0, .me, seconds) }
        let othersGaps = (gaps[.others] ?? []).filter { lost($0, .others, seconds) }.map { playingPart($0) }.filter { $0 > 1 }
        let heard = heard(theirs)
        let ends = Dictionary(grouping: events.filter { $0.kind == .ended }) { $0.track! }

        var takes: [Take] = []
        for number in Set(events.compactMap(\.take)).sorted() {
            takes.append(try await take(number, mine, listener))
        }
        return Outcome(
            id: session.id, mode: session.info.mode, app: session.info.app, started: session.info.started, seconds: seconds,
            finished: !ends.isEmpty, takes: takes, changes: changes,
            myLoss: myGaps.reduce(0) { $0 + $1.length }, myLongestLoss: myGaps.map(\.length).max() ?? 0,
            othersLoss: othersGaps.reduce(0, +), othersLongestLoss: othersGaps.max() ?? 0,
            mySilence: silence(mine, gaps[.me] ?? []),
            playingSeconds: heard.playing, heardSeconds: heard.sound, deadBlocks: deadBlocks(mine, theirs),
            deafAfter: events.first { $0.kind == .refused || $0.kind == .cannotHear }?.at,
            channels: Array(Set(events.filter { $0.kind == .format && $0.track == .me }.compactMap { $0.levels?.count })).sorted(),
            myDrift: ends[.me]?.first?.rate, othersDrift: ends[.others]?.first?.rate,
            echoSpeakers: try echo(theirs, headphones: false), echoHeadphones: try echo(theirs, headphones: true)
        )
    }

    private func levels(_ file: WaveReader) throws -> [Float] {
        let size = Int(Self.step * Audio.rate)
        var result: [Float] = []
        var start = 0
        while start < file.frames {
            let block = try file.read(from: start, count: size * 600)
            guard !block.isEmpty else { break }
            for low in stride(from: 0, to: block.count, by: size) {
                result.append(Audio.decibels(Audio.rms(block[low..<min(low + size, block.count)])))
            }
            start += block.count
        }
        return result
    }

    private func last<T>(_ field: KeyPath<Event, T?>, at time: Double) -> T? {
        events.last { $0.at <= time && $0[keyPath: field] != nil }?[keyPath: field] ?? events.first { $0[keyPath: field] != nil }?[keyPath: field]
    }

    private func spans(_ test: (Activity) -> Bool) -> [ClosedRange<Double>] {
        let changes = events.filter { $0.activity != nil }
        return changes.indices.compactMap { index in
            guard test(changes[index].activity!) else { return nil }
            let end = index + 1 < changes.count ? changes[index + 1].at : Double.greatestFiniteMagnitude
            return changes[index].at...max(changes[index].at, end)
        }
    }

    private func changes() -> [Change] {
        events.filter { $0.kind == .interrupted }.compactMap { event in
            guard let track = event.track else { return nil }
            let back = events.first { $0.kind == .recovered && $0.track == track && $0.at >= event.at }
            return Change(track: track, reason: event.note ?? "", seconds: back.map { $0.at - event.at })
        }
    }

    private func lost(_ gap: Gap, _ track: Track, _ seconds: Double) -> Bool {
        guard gap.start > 0 else { return false }
        if gap.end >= seconds - 0.1, gap.length < 0.5 { return false }
        return !events.contains { event in
            guard event.kind == .interrupted, event.track == track, Change.reasons.contains(event.note ?? "") else { return false }
            let back = events.first { $0.kind == .recovered && $0.track == track && $0.at >= event.at }?.at ?? seconds
            return gap.start < back + 1 && gap.end > event.at - 1
        }
    }

    private func playingPart(_ gap: Gap) -> Double {
        spans { !$0.playing.isEmpty }.reduce(0) { $0 + max(0, min($1.upperBound, gap.end) - max($1.lowerBound, gap.start)) }
    }

    private func silence(_ levels: [Float], _ gaps: [Gap]) -> Double {
        var longest = 0
        var current = 0
        for (index, level) in levels.enumerated() {
            let time = Double(index) * Self.step
            let inGap = gaps.contains { time + Self.step > $0.start && time < $0.end }
            current = level <= Audio.silence && !inGap ? current + 1 : 0
            longest = max(longest, current)
        }
        return Double(longest) * Self.step
    }

    private func heard(_ levels: [Float]) -> (playing: Double, sound: Double) {
        let spans = spans { activity in
            guard let app = session.info.app else { return !activity.playing.isEmpty }
            return activity.playing.contains { app.matches($0) }
        }
        var playing = 0
        var sound = 0
        for span in spans {
            let low = min(levels.count, Int(span.lowerBound / Self.step))
            let high = span.upperBound > 1e9 ? levels.count : min(levels.count, Int(span.upperBound / Self.step))
            guard high > low else { continue }
            playing += high - low
            sound += levels[low..<high].count { $0 > -60 }
        }
        return (Double(playing) * Self.step, Double(sound) * Self.step)
    }

    private func deadBlocks(_ mine: [Float], _ theirs: [Float]) -> Int {
        let size = Int(300 / Self.step)
        let playing = spans { !$0.playing.isEmpty }
        return stride(from: 0, to: min(mine.count, theirs.count), by: size).count { low in
            let high = min(low + size, mine.count, theirs.count)
            guard high - low >= Int(60 / Self.step) else { return false }
            let start = Double(low) * Self.step
            let end = Double(high) * Self.step
            let busy = playing.reduce(0) { $0 + max(0, min($1.upperBound, end) - max($1.lowerBound, start)) }
            let deaf = busy > (end - start) / 2 && theirs[low..<high].allSatisfy { $0 < -90 }
            return deaf || mine[low..<high].allSatisfy { $0 <= Audio.silence }
        }
    }

    private func take(_ number: Int, _ levels: [Float], _ listener: (any Listening)?) async throws -> Take {
        var latest: [Int: Gap] = [:]
        for event in events where event.take == number && event.sentence != nil { latest[event.sentence!] = event.gap }
        let spans = latest.values.sorted { $0.start < $1.start }
        let windows = spans.flatMap { span -> ArraySlice<Float> in
            let low = min(levels.count, Int(span.start / Self.step))
            return levels[low..<min(levels.count, max(low, Int(span.end / Self.step)))]
        }.sorted()
        let loud = windows.suffix(max(1, windows.count / 2))
        let speech = loud.isEmpty ? Audio.silence : 10 * log10(loud.reduce(0) { $0 + pow(10, $1 / 10) } / Float(loud.count))
        let start = spans.first?.start ?? 0
        let end = spans.last?.end ?? 0
        let gain = min(60, Self.target - speech)
        var hits: Int?
        if let listener {
            var total = 0
            let scale = pow(10, gain / 20)
            for (index, span) in latest.sorted(by: { $0.key < $1.key }) {
                let sound = try me.seconds(span.start...span.end).map { min(0.98, max(-0.98, $0 * scale)) }
                total += Words.hits(try await listener.hear(sound), in: Words.sentences[index])
            }
            hits = total
        }
        let app = session.info.app
        let held = app.map { app in
            let held = self.spans { $0.holders.contains { app.matches($0) } }
                .reduce(0) { $0 + max(0, min($1.upperBound, end) - max($1.lowerBound, start)) }
            return end > start && held / (end - start) > 0.9
        } ?? false
        let holders = Set(self.events.filter { $0.at <= end }.compactMap(\.activity).flatMap(\.holders)).sorted()
        return Take(
            number: number, headphones: last(\.route, at: end)?.headphones ?? false, microphone: last(\.microphone, at: end),
            sentences: latest.count, held: held, holders: holders, speech: speech, noise: windows.isEmpty ? Audio.silence : windows[windows.count / 10],
            gain: gain, hits: hits
        )
    }

    private func echo(_ levels: [Float], headphones: Bool) throws -> Echo? {
        let size = Int(EchoMeter.seconds / Self.step)
        let starts = stride(from: 0, to: max(0, levels.count - size), by: size).filter { low in
            let time = Double(low) * Self.step
            guard let now = last(\.route, at: time), let then = last(\.route, at: time + EchoMeter.seconds),
                  now == then, now.headphones == headphones
            else { return false }
            return levels[low..<low + size].count { $0 > -50 } > size / 2
        }
        let chosen = starts.count <= 100 ? starts : (0..<100).map { starts[$0 * starts.count / 100] }
        let count = Int(EchoMeter.seconds * Audio.rate)
        return EchoMeter().measure(try chosen.map { low in
            let frame = Int(Double(low) * Self.step * Audio.rate)
            return (try me.read(from: frame, count: count), try others.read(from: frame, count: count))
        })
    }
}
