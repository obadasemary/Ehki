import EhkiCore
import EhkiLibrary
import Foundation

struct SharedBook: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var changed: Date
        var body: Data?
        var base: Date?

        var isWaiting: Bool { base != changed }
        var envelope: Envelope { Envelope(changed: changed, body: body) }
    }

    static let step = 0.001
    static let markLife = 90.0 * 86_400

    private(set) var entries: [String: Entry] = [:]
    private(set) var newer: Set<String> = []

    var waiting: [String] { entries.filter { $0.value.isWaiting && !newer.contains($0.key) }.map(\.key) }

    @discardableResult
    mutating func note(_ name: String, _ body: Data?, at now: Date) -> Bool {
        let before = entries[name]
        guard before == nil || before?.body != body else { return false }
        let changed = before.map { max(now, $0.changed + Self.step) } ?? now
        entries[name] = Entry(changed: changed, body: body, base: before?.base)
        return true
    }

    mutating func adopt(_ name: String, _ body: Data, changed: Date) {
        guard entries[name] == nil else { return }
        entries[name] = Entry(changed: changed, body: body)
    }

    mutating func receive(_ name: String, _ envelope: Envelope) {
        guard envelope.version <= Envelope.newest else {
            newer.insert(name)
            return
        }
        newer.remove(name)
        guard let mine = entries[name] else {
            entries[name] = Entry(changed: envelope.changed, body: envelope.body, base: envelope.changed)
            return
        }
        if mine.envelope == envelope || (mine.isWaiting && mine.base == envelope.changed) {
            entries[name]?.base = envelope.changed
        } else if mine.isWaiting {
            entries[name] = Self.merged(mine.envelope, envelope)
        } else if envelope.wins(over: mine.envelope) {
            entries[name] = Entry(changed: envelope.changed, body: envelope.body, base: envelope.changed)
        } else {
            entries[name]?.base = envelope.changed
        }
    }

    private static func merged(_ mine: Envelope, _ theirs: Envelope) -> Entry {
        let winner = mine.wins(over: theirs) ? mine : theirs
        if let a = mine.body, let b = theirs.body, let joined = SharedWord.joined(winner.body == a ? a : b, winner.body == a ? b : a), joined != winner.body {
            return Entry(changed: max(mine.changed, theirs.changed) + step, body: joined, base: theirs.changed)
        }
        return Entry(changed: winner.changed, body: winner.body, base: theirs.changed)
    }

    mutating func sent(_ name: String, _ envelope: Envelope) {
        entries[name]?.base = envelope.changed
    }

    mutating func removedFromCloud(_ name: String) {
        newer.remove(name)
        guard let entry = entries[name] else { return }
        if entry.body == nil { entries[name] = nil } else { entries[name]?.base = nil }
    }

    mutating func forgetCloud(except seen: Set<String> = []) {
        newer.formIntersection(seen)
        for name in entries.keys where !seen.contains(name) { entries[name]?.base = nil }
    }

    func oldMarks(_ now: Date) -> [String] {
        entries.filter { $0.value.body == nil && $0.value.changed < now - Self.markLife }.map(\.key)
    }

    mutating func drop(_ names: some Sequence<String>) {
        for name in names { entries[name] = nil }
    }
}

struct SharedWord: Codable, Equatable {
    static let prefix = "word-"

    var written: String
    var heard: [String]

    static func name(_ id: UUID) -> String { prefix + id.uuidString }
    static func id(_ name: String) -> UUID? { name.hasPrefix(prefix) ? UUID(uuidString: String(name.dropFirst(prefix.count))) : nil }

    static func joined(_ winner: Data, _ other: Data) -> Data? {
        guard var word = try? JSONDecoder().decode(Self.self, from: winner), let second = try? JSONDecoder().decode(Self.self, from: other) else { return nil }
        word.add(second.heard)
        return try? Plain.encode(word)
    }

    mutating func add(_ more: [String]) {
        var seen = Set(heard.map(Word.spellingKey))
        heard += more.filter { seen.insert(Word.spellingKey($0)).inserted }
    }
}

extension SharedBook {
    static func body(_ word: Word) -> Data? { try? Plain.encode(SharedWord(written: word.written, heard: word.heard)) }

    var knowsWords: Bool { entries.keys.contains { $0.hasPrefix(SharedWord.prefix) } }

    private var liveWords: [(name: String, id: UUID, changed: Date, word: SharedWord)] {
        entries.compactMap { name, entry in
            guard let id = SharedWord.id(name), let body = entry.body, let word = try? JSONDecoder().decode(SharedWord.self, from: body) else { return nil }
            return (name, id, entry.changed, word)
        }
    }

    mutating func wordsChanged(from before: [Word], to after: [Word], at now: Date) {
        let kept = Set(after.map(\.id))
        for word in before where !kept.contains(word.id) { note(SharedWord.name(word.id), nil, at: now) }
        let known = Dictionary(before.map { ($0.id, $0) }) { first, _ in first }
        for word in after where known[word.id] != word { if let body = Self.body(word) { note(SharedWord.name(word.id), body, at: now) } }
    }

    mutating func meet(_ words: [Word], at now: Date) {
        let isFirst = !knowsWords
        for (index, word) in words.enumerated() {
            guard let body = Self.body(word) else { continue }
            let name = SharedWord.name(word.id)
            if isFirst {
                adopt(name, body, changed: Date(timeIntervalSince1970: Double(words.count - index)))
            } else if let entry = entries[name] {
                if let known = entry.body, let joined = SharedWord.joined(known, body) { note(name, joined, at: now) }
            } else {
                note(name, body, at: now)
            }
        }
    }

    mutating func joinTwins(at now: Date) {
        let groups = Dictionary(grouping: liveWords) { $0.word.written.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        for twins in groups.values where twins.count > 1 {
            let sorted = twins.sorted { $0.name < $1.name }
            var word = sorted[0].word
            for other in sorted.dropFirst() {
                word.add(other.word.heard)
                note(other.name, nil, at: now)
            }
            if let body = try? Plain.encode(word) { note(sorted[0].name, body, at: now) }
        }
    }

    func words(after current: [Word]) -> [Word] {
        var live = Dictionary(liveWords.map { ($0.id, $0) }) { first, _ in first }
        let kept = current.compactMap { word -> Word? in
            if let found = live.removeValue(forKey: word.id) { return Word(id: word.id, written: found.word.written, heard: found.word.heard) }
            return entries[SharedWord.name(word.id)] == nil ? word : nil
        }
        var words = kept
        for item in live.values.sorted(by: { ($0.changed, $0.name) < ($1.changed, $1.name) }) {
            let place = words.firstIndex { (entries[SharedWord.name($0.id)]?.changed ?? .distantPast) <= item.changed } ?? words.endIndex
            words.insert(Word(id: item.id, written: item.word.written, heard: item.word.heard), at: place)
        }
        return words
    }
}

public enum SharedValue: Codable, Equatable, Sendable {
    case text(String)
    case number(Int)
    case yes(Bool)
}

extension SharedBook {
    private static let settingPrefix = "setting-"

    mutating func settingChanged(_ key: String, to value: SharedValue, at now: Date) {
        guard let body = try? Plain.encode(value) else { return }
        note(Self.settingPrefix + key, body, at: now)
    }

    mutating func meet(_ settings: [String: SharedValue]) {
        for (key, value) in settings {
            guard let body = try? Plain.encode(value) else { continue }
            adopt(Self.settingPrefix + key, body, changed: Date(timeIntervalSince1970: 0))
        }
    }

    var settings: [String: SharedValue] {
        var found: [String: SharedValue] = [:]
        for (name, entry) in entries where name.hasPrefix(Self.settingPrefix) {
            guard let body = entry.body, let value = try? JSONDecoder().decode(SharedValue.self, from: body) else { continue }
            found[String(name.dropFirst(Self.settingPrefix.count))] = value
        }
        return found
    }
}

extension SharedBook {
    private static let dayPrefix = "day-"
    private static let clearedName = "numbers-cleared"

    private static func name(_ origin: Origin) -> String { "\(dayPrefix)\(origin.device)_\(origin.day)" }

    private static func origin(_ name: String) -> Origin? {
        let parts = name.dropFirst(dayPrefix.count).split(separator: "_")
        guard name.hasPrefix(dayPrefix), parts.count == 2 else { return nil }
        return Origin(device: String(parts[0]), day: String(parts[1]))
    }

    private var clearedAt: Date? {
        entries[Self.clearedName]?.body.flatMap { try? JSONDecoder().decode(Date.self, from: $0) }
    }

    var days: [Origin: DayTotal] {
        let cleared = clearedAt ?? .distantPast
        var found: [Origin: DayTotal] = [:]
        for (name, entry) in entries where entry.changed > cleared {
            guard let origin = Self.origin(name), let body = entry.body else { continue }
            found[origin] = try? JSONDecoder().decode(DayTotal.self, from: body)
        }
        return found
    }

    mutating func count(_ tallies: [Tally], for device: String, in zone: TimeZone, at now: Date) {
        let totals = SharedTotals(device: device, zone: zone, days: [:])
        let known = days
        for (origin, day) in Dictionary(grouping: tallies, by: totals.origin) where origin.device == device {
            let total = DayTotal(day)
            guard total.dictations >= known[origin]?.dictations ?? 0, let body = try? Plain.encode(total) else { continue }
            note(Self.name(origin), body, at: now)
        }
    }

    mutating func countOne(_ tally: Tally, for device: String, in zone: TimeZone, at now: Date) {
        let origin = SharedTotals(device: device, zone: zone, days: [:]).origin(of: tally)
        guard origin.device == device else { return }
        var total = days[origin] ?? DayTotal()
        total.add(tally)
        if let body = try? Plain.encode(total) { note(Self.name(origin), body, at: now) }
    }

    mutating func uncount(_ tally: Tally, for device: String, in zone: TimeZone, at now: Date) {
        let origin = SharedTotals(device: device, zone: zone, days: [:]).origin(of: tally)
        guard origin.device == device, var total = days[origin] else { return }
        total.subtract(tally)
        note(Self.name(origin), total.dictations == 0 ? nil : try? Plain.encode(total), at: now)
    }

    mutating func forgetDays(of device: String, at now: Date) {
        for name in entries.keys where Self.origin(name)?.device == device { note(name, nil, at: now) }
    }

    mutating func clearNumbers(at now: Date) {
        for name in entries.keys where Self.origin(name) != nil { note(name, nil, at: now) }
        note(Self.clearedName, try? Plain.encode(now), at: now)
    }

    mutating func obeyClearing(at now: Date) {
        guard let clearedAt else { return }
        for (name, entry) in entries where Self.origin(name) != nil && entry.changed <= clearedAt { note(name, nil, at: now) }
    }
}
