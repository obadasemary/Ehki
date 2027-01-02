import EhkiCore
@testable import EhkiLibrary
@testable import EhkiSync
import Foundation
import Synchronization
import Testing

struct Broken: Error {}

actor Shelf: SharedHistory {
    var items: [UUID: Dictation]
    var isLocked = false
    var adopted: Int?
    var limit: Int?
    private let now: @Sendable () -> Date

    init(_ items: [Dictation], now: @escaping @Sendable () -> Date) {
        self.items = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        self.now = now
    }

    func set(locked: Bool) { isLocked = locked }
    func empty() { items = [:] }
    func put(_ dictation: Dictation) { items[dictation.id] = dictation }
    func take(_ id: UUID) { items[id] = nil }

    func everything() throws -> [Dictation] {
        if isLocked { throw Broken() }
        return Array(items.values)
    }

    func tallies() throws -> [Tally] { try everything().map(Tally.init) }

    func keep(_ dictations: [Dictation]) throws {
        if isLocked { throw Broken() }
        for dictation in dictations { items[dictation.id] = dictation }
    }

    func drop(_ ids: Set<Dictation.ID>) throws {
        if isLocked { throw Broken() }
        for id in ids { items[id] = nil }
    }

    func adoptLimit(days: Int) { adopted = days }
}

actor Cabinet: SharedMeetings {
    var items: [UUID: Paper] = [:]
    var isLocked = false

    struct Paper: Codable, Equatable {
        var started: Date
        var text: String
        var isFinished = true
        var hasSound = true
    }

    private struct Copy: Codable {
        var started: Date
        var text: String
    }

    func set(locked: Bool) { isLocked = locked }
    func empty() { items = [:] }
    func put(_ paper: Paper, _ id: UUID) { items[id] = paper }
    func take(_ id: UUID) { items[id] = nil }

    private func data(_ paper: Paper) -> Data? { paper.isFinished ? try? Plain.encode(Copy(started: paper.started, text: paper.text)) : nil }

    func stamps() throws -> [UUID: MeetingStamp] {
        if isLocked { throw Broken() }
        return items.mapValues { MeetingStamp(started: $0.started, print: data($0).map(MeetingStamp.print)) }
    }

    func text(of id: UUID) -> Data? { items[id].flatMap(data) }

    func keep(_ text: Data, as id: UUID) throws -> MeetingKept {
        if isLocked { throw Broken() }
        guard let copy = try? JSONDecoder().decode(Copy.self, from: text) else { return .unreadable }
        if items[id]?.isFinished == false { return .busy }
        items[id] = Paper(started: copy.started, text: copy.text, hasSound: items[id]?.hasSound ?? false)
        return .kept(print: MeetingStamp.print(of: text))
    }

    func drop(_ ids: Set<UUID>) throws {
        if isLocked { throw Broken() }
        for id in ids { items[id] = nil }
    }
}

final class Desk: SharedApp {
    let notes: SharedNotes
    let inside: Mutex<(words: [Word], settings: [String: SharedValue])>

    init(_ notes: SharedNotes, words: [Word], settings: [String: SharedValue]) {
        self.notes = notes
        inside = Mutex((words, settings))
    }

    var words: [Word] { inside.withLock { $0.words } }
    var settings: [String: SharedValue] { inside.withLock { $0.settings } }

    func meet() async {
        let (words, settings) = inside.withLock { $0 }
        notes.meet(words: words, settings: settings)
        await sharedChanged()
    }

    func sharedChanged() async {
        inside.withLock { inside in
            inside.words = notes.words(after: inside.words)
            inside.settings.merge(notes.settings) { $1 }
        }
    }

    func edit(_ change: (inout [Word]) -> Void) {
        let (before, after) = inside.withLock { inside in
            let before = inside.words
            change(&inside.words)
            return (before, inside.words)
        }
        notes.wordsChanged(from: before, to: after)
    }

    func set(_ key: String, _ value: SharedValue) {
        inside.withLock { $0.settings[key] = value }
        notes.settingChanged(key, to: value)
    }
}

final class Clock: Sendable {
    private let time = Mutex(Date(timeIntervalSince1970: 1_800_000_000))
    var now: Date { time.withLock { $0 } }
    func pass(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

final class Flag: Sendable {
    private let value = Mutex<Bool?>(true)
    var isOn: Bool? { value.withLock { $0 } }
    func set(_ isOn: Bool?) { value.withLock { $0 = isOn } }
}

final class Device: @unchecked Sendable {
    let folder: URL
    let keys: FakeSharedKeys
    let clock: Clock
    let server: FakeICloud
    private(set) var cloud: FakeCloud
    private(set) var notes: SharedNotes
    private(set) var desk: Desk
    private(set) var shelf: Shelf
    let cabinet = Cabinet()
    private(set) var sync: Sync!
    let keychain = Flag()
    let statuses = Mutex<[SyncStatus]>([])

    init(
        _ server: FakeICloud, clock: Clock, keys: FakeSharedKeys = FakeSharedKeys(), words: [Word] = [], settings: [String: SharedValue] = [:],
        items: [Dictation] = [], batch: Int = 250
    ) {
        folder = URL.temporaryDirectory.appending(path: "ehki-sync-\(UUID().uuidString)")
        self.server = server
        self.keys = keys
        self.clock = clock
        cloud = FakeCloud(server, batch: batch)
        notes = SharedNotes(folder: folder) { clock.now }
        desk = Desk(notes, words: words, settings: settings)
        shelf = Shelf(items) { clock.now }
        make()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func make() {
        let clock = clock
        sync = Sync(
            cloud: cloud, notes: notes, keys: keys, sharesKeychain: { [keychain] in keychain.isOn }, app: desk, history: shelf, meetings: cabinet, folder: folder,
            pause: .seconds(3600), now: { clock.now }
        ) { [weak self] status in self?.statuses.withLock { $0.append(status) } }
    }

    func relaunch(words: [Word]? = nil, settings: [String: SharedValue]? = nil, batch: Int = 250) async {
        await sync.stop()
        let clock = clock
        cloud = FakeCloud(server, batch: batch)
        notes = SharedNotes(folder: folder) { clock.now }
        desk = Desk(notes, words: words ?? desk.words, settings: settings ?? desk.settings)
        make()
        await sync.start()
    }

    var status: SyncStatus { statuses.withLock { $0.last ?? SyncStatus() } }

    func on(_ zones: Set<CloudZone> = Set(CloudZone.allCases), sendsOld: Bool = true) async {
        await sync.start()
        await sync.turnOn(zones, sendsOld: sendsOld)
    }

    func dictate(_ dictation: Dictation) async {
        notes.dictated(dictation)
        await shelf.put(dictation)
        await sync.changed()
    }

    func delete(_ dictation: Dictation) async {
        await sync.willDelete(dictation.id)
        await shelf.take(dictation.id)
        await sync.deleted([dictation])
        await sync.changed()
    }

    func deleteAll(everywhere: Bool) async {
        await sync.willDeleteAll(everywhere: everywhere)
        await shelf.empty()
        await sync.changed()
    }

    func write(_ text: String, _ id: UUID = UUID(), isFinished: Bool = true) async {
        let old = await cabinet.items[id]
        if isFinished { await sync.willUpdateMeeting(id) }
        await cabinet.put(.init(started: old?.started ?? clock.now, text: text, isFinished: isFinished, hasSound: old?.hasSound ?? true), id)
        await sync.changed()
    }

    func deleteMeeting(_ id: UUID) async {
        await sync.willDeleteMeeting(id)
        await cabinet.take(id)
        await sync.changed()
    }

    func meetings() async -> [String] { await cabinet.items.values.map(\.text).sorted() }

    func texts() async -> Set<String> { Set(await shelf.items.values.map(\.text)) }
    var written: [String] { desk.words.map(\.written) }
    var counted: Int { notes.totals?.days.values.reduce(0) { $0 + $1.dictations } ?? 0 }

    func numbers() async throws -> Int {
        let tallies = try await shelf.tallies()
        return notes.totals?.joined(with: tallies).reduce(0) { $0 + $1.dictations } ?? tallies.count
    }
}

func said(_ text: String, _ clock: Clock, daysAgo: Double = 0) -> Dictation {
    Dictation(
        date: clock.now - daysAgo * 86_400, text: text, heard: text, appName: "Notes", appBundleID: nil, listener: .tinyASR, speakingTime: 2,
        waitingTime: 1
    )
}

func word(_ written: String, _ heard: String...) -> Word { Word(written: written, heard: heard) }
