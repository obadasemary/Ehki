import EhkiCore
import EhkiLibrary
import EhkiSync
import Foundation
import Observation

struct ICloudParts: Sendable {
    let cloud: any Cloud
    let keys: any SharedKeys
    let sharesKeychain: @Sendable () -> Bool?

    #if os(macOS)
    static func ofThisApp() -> ICloudParts? {
        CloudRights.ofThisApp().map {
            ICloudParts(
                cloud: CloudKitCloud(container: $0.container), keys: KeychainSharedKeys(group: $0.keychainGroup), sharesKeychain: { KeychainSwitch.isOn() }
            )
        }
    }
    #endif
}

@MainActor
protocol MeetingKeeper: SharedMeetings, AnyObject {
    var sync: Sync? { get set }
}

@MainActor
@Observable
final class ICloud {
    private(set) var status = SyncStatus()
    private(set) var totals: SharedTotals?
    private(set) var isTurningOn = false
    @ObservationIgnored private let notes: SharedNotes
    @ObservationIgnored private let words: WordStore
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let history: History
    @ObservationIgnored private var sync: Sync!
    @ObservationIgnored fileprivate weak var meetings: (any MeetingKeeper)?
    @ObservationIgnored private var lastLook = ContinuousClock.now
    private static let pause = Duration.seconds(60)
    private static let longestGoodbye = Duration.seconds(3)

    init(parts: ICloudParts, folder: URL, words: WordStore, settings: AppSettings, history: History) {
        notes = SharedNotes(folder: folder)
        self.words = words
        self.settings = settings
        self.history = history
        let door = Door()
        sync = Sync(
            cloud: parts.cloud, notes: notes, keys: parts.keys, sharesKeychain: parts.sharesKeychain, app: door, history: HistoryDoor(history: history, door: door),
            meetings: MeetingsDoor(door: door), folder: folder, report: { await door.iCloud?.show($0) }
        )
        door.iCloud = self
        history.sync = sync
        history.onAdd = { [notes] in notes.dictated($0) }
        words.onChange = { [weak self, notes] before, after in
            notes.wordsChanged(from: before, to: after)
            self?.tell()
        }
        settings.onShare = { [weak self, notes] key, value in
            notes.settingChanged(key, to: value)
            self?.tell()
        }
    }

    func share(_ meetings: some MeetingKeeper) {
        self.meetings = meetings
        meetings.sync = sync
    }

    var isOn: Bool { CloudZone.allCases.contains { status.part($0) != .off } }
    var sharesHistory: Bool { status.history != .off }
    var sharesMeetings: Bool { status.meetings != .off }
    var sharesNumbers: Bool { status.shared != .off }

    func start() async {
        await tellLimit()
        await sync.start()
    }

    func origin(of date: Date) -> Origin? { notes.origin(of: date) }

    func turnOn(_ zones: Set<CloudZone>, sendsOld: Bool = true) async {
        isTurningOn = true
        await sync.turnOn(zones, sendsOld: sendsOld)
        isTurningOn = false
    }

    func turnOff(_ zone: CloudZone, erasing: Bool) { Task { await sync.turnOff(zone, erasing: erasing) } }
    func sendAgain(_ zone: CloudZone) { Task { await sync.sendAgain(zone) } }
    func goOnWithoutKey() { Task { await sync.goOnWithoutKey() } }

    func limitChanged() { Task { await tellLimit() } }

    private func tellLimit() async {
        await sync.setLimit(days: settings.historyLimit.days, keepsNew: settings.historyLimit != .off, wasChosen: settings.choseHistoryLimit)
    }

    func lookAgain(evenIfJustLooked: Bool = false) {
        guard evenIfJustLooked || ContinuousClock.now - lastLook > Self.pause else { return }
        lastLook = .now
        Task { await sync.refresh() }
    }

    private func tell() {
        totals = notes.totals
        Task { await sync.changed() }
    }

    func waitUntilDone() async {
        for _ in 0..<2 {
            await Task.yield()
            await sync.waitUntilDone()
        }
    }

    func finish() async {
        let stopping = Task { await sync.stop() }
        let waiting = Task {
            try? await Task.sleep(for: Self.longestGoodbye)
            if !Task.isCancelled { await sync.interrupt() }
        }
        await stopping.value
        waiting.cancel()
    }

    fileprivate func show(_ status: SyncStatus) {
        self.status = status
        totals = notes.totals
    }

    fileprivate func meet() {
        notes.meet(words: words.words, settings: settings.chosen)
        takeShared()
    }

    fileprivate func takeShared() {
        words.take(notes.words(after: words.words))
        settings.take(notes.settings)
        totals = notes.totals
    }

    fileprivate func adoptLimit(days: Int) {
        guard let limit = HistoryLimit.allCases.first(where: { $0.days == days }) else { return }
        settings.historyLimit = limit
        history.apply(limit)
    }

    func tallies(onlyHere: Bool = false) -> [Tally] {
        guard sharesNumbers, let totals else { return history.tallies }
        return totals.joined(with: history.tallies, onlyHere: onlyHere)
    }
}

@MainActor
private final class Door: SharedApp {
    weak var iCloud: ICloud?

    func meet() async { iCloud?.meet() }
    func sharedChanged() async { iCloud?.takeShared() }
}

@MainActor
private struct HistoryDoor: SharedHistory {
    let history: History
    let door: Door

    func everything() async throws -> [Dictation] {
        try await history.inLibrary { [history] in history.withFixes(try await $0.dictations(matching: "", before: nil, limit: .max)) }
    }

    func tallies() async throws -> [Tally] { try await history.inLibrary { try await $0.tallies() } }

    func keep(_ dictations: [Dictation]) async throws {
        try await history.inLibrary { try await $0.keep(dictations) }
        history.refresh()
    }

    func drop(_ ids: Set<Dictation.ID>) async throws {
        try await history.inLibrary { try await $0.delete(ids) }
        history.refresh()
    }

    func adoptLimit(days: Int) async { door.iCloud?.adoptLimit(days: days) }
}

@MainActor
private struct MeetingsDoor: SharedMeetings {
    struct Closed: Error {}

    let door: Door

    private func meetings() throws -> any MeetingKeeper {
        guard let meetings = door.iCloud?.meetings else { throw Closed() }
        return meetings
    }

    func stamps() async throws -> [UUID: MeetingStamp] { try await meetings().stamps() }
    func text(of id: UUID) async -> Data? { await (try? meetings())?.text(of: id) }
    func keep(_ text: Data, as id: UUID) async throws -> MeetingKept { try await meetings().keep(text, as: id) }
    func drop(_ ids: Set<UUID>) async throws { try await meetings().drop(ids) }
}
