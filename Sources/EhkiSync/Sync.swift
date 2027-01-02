import EhkiLibrary
import Foundation

public protocol SharedHistory: Sendable {
    func everything() async throws -> [Dictation]
    func tallies() async throws -> [Tally]
    func keep(_ dictations: [Dictation]) async throws
    func drop(_ ids: Set<Dictation.ID>) async throws
    func adoptLimit(days: Int) async
}

public protocol SharedApp: Sendable {
    func meet() async
    func sharedChanged() async
}

public struct SyncStatus: Equatable, Sendable {
    public enum Part: Equatable, Sendable {
        case off
        case upToDate
        case waiting
        case signedOut
        case full
        case keychainOff
        case waitingForKey
        case missingFromCloud
    }

    public var shared = Part.off
    public var history = Part.off
    public var meetings = Part.off
    public var isLooking = false
    public var isErasing: Set<CloudZone> = []
    public var wasOtherAccount = false
    public var restoredDictations = 0
    public var restoredWords = 0
    public var restoredMeetings = 0

    public init() {}

    public func part(_ zone: CloudZone) -> Part {
        switch zone {
        case .shared: shared
        case .history: history
        case .meetings: meetings
        }
    }
}

public actor Sync: CloudListener {
    private struct State: Codable {
        var account: String?
        var on: Set<CloudZone> = []
        var hasFetched: Set<CloudZone> = []
        var made: Set<CloudZone> = []
        var asks: Set<CloudZone> = []
        var erasing: Set<CloudZone> = []
        var missingKeys: Set<String> = []
        var goesOnWithoutKey = false
        var wasOtherAccount = false
        var token: Data?
    }

    private let cloud: any Cloud
    private let notes: SharedNotes
    private let keys: any SharedKeys
    private let sharesKeychain: @Sendable () -> Bool?
    private let app: any SharedApp
    private let history: any SharedHistory
    private let meetings: any SharedMeetings
    private let files: SyncFiles
    private let now: @Sendable () -> Date
    private let pause: Duration
    private let report: @Sendable (SyncStatus) async -> Void

    private var state: State
    private var book: HistoryBook
    private var meetingBook: MeetingBook
    private var account = CloudAccount.notReady
    private var status = SyncStatus()
    private var outgoing: [UUID: Dictation] = [:]
    private var outgoingMeetings: Set<UUID> = []
    private var sentPrints: [UUID: String] = [:]
    private var seen: [CloudZone: Set<String>]?
    private var isRunning = false
    private var isStarted = false
    private var unstored: Set<CloudZone> = []
    private var sealing: SharedKey?
    private var isFull = false
    private var fetchFailed = false
    private var limitDays: Int?
    private var limitWasChosen = true
    private var keepsNew = true
    private var running: Task<Void, Never>?
    private var queued: Task<Void, Never>?
    private var queuedFetches = false
    private var retry: Task<Void, Never>?
    private var failures = 0

    public init(
        cloud: any Cloud, notes: SharedNotes, keys: any SharedKeys, sharesKeychain: @escaping @Sendable () -> Bool?, app: any SharedApp,
        history: any SharedHistory, meetings: any SharedMeetings, folder: URL, pause: Duration = .seconds(30), now: @escaping @Sendable () -> Date = { .now },
        report: @escaping @Sendable (SyncStatus) async -> Void = { _ in }
    ) {
        self.cloud = cloud
        self.notes = notes
        self.keys = keys
        self.sharesKeychain = sharesKeychain
        self.app = app
        self.history = history
        self.meetings = meetings
        self.pause = pause
        self.now = now
        self.report = report
        files = SyncFiles(folder: folder)
        let savedState = files.read(State.self, "state")
        let savedBook = files.read(HistoryBook.self, "history")
        let savedMeetings = files.read(MeetingBook.self, "meetings")
        state = savedState ?? State()
        book = savedBook ?? HistoryBook()
        meetingBook = savedMeetings ?? MeetingBook()
        if notes.wasLost || savedBook == nil || savedMeetings == nil || savedState == nil {
            state.token = nil
            state.hasFetched = []
        }
    }

    public func start() async {
        isStarted = true
        guard !state.on.isEmpty || !state.erasing.isEmpty else { return await tell() }
        if !state.on.isEmpty { await app.meet() }
        await sync()
    }

    public func stop() async {
        isStarted = false
        retry?.cancel()
        await running?.value
        await cloud.stop()
        isRunning = false
    }

    public func waitUntilDone() async { await (queued ?? running)?.value }

    public func interrupt() async { await cloud.stop() }

    public func turnOn(_ zones: Set<CloudZone>, sendsOld: Bool = true) async {
        do { try notes.turnOn() } catch { return }
        state.on.formUnion(zones)
        state.asks.subtract(zones)
        state.erasing.subtract(zones)
        state.wasOtherAccount = false
        if zones.contains(.history) {
            book.sendsFrom = sendsOld ? nil : now()
            book.clearedHere = nil
        }
        if zones.contains(.meetings) { meetingBook.sendsFrom = sendsOld ? nil : now() }
        (status.restoredWords, status.restoredDictations, status.restoredMeetings) = (0, 0, 0)
        startAgain()
        save()
        await app.meet()
        await sync()
    }

    public func turnOff(_ zone: CloudZone, erasing: Bool) async {
        state.on.remove(zone)
        state.asks.remove(zone)
        if erasing {
            state.erasing.insert(zone)
            forget(zone)
        }
        startAgain()
        save()
        await cloud.stop()
        isRunning = false
        await sync()
    }

    public func sendAgain(_ zone: CloudZone) async {
        guard state.asks.remove(zone) != nil else { return }
        forget(zone)
        startAgain()
        save()
        await sync()
    }

    public func goOnWithoutKey() async {
        state.goesOnWithoutKey = true
        save()
        await sync()
    }

    public func setLimit(days: Int?, keepsNew: Bool, wasChosen: Bool) async {
        let isWider = (days ?? .max) > (limitDays ?? .max) || (keepsNew && !self.keepsNew)
        (limitDays, self.keepsNew, limitWasChosen) = (days, keepsNew, wasChosen)
        guard isStarted, state.on.contains(.history) else { return }
        if isWider { startAgain() }
        await sync()
    }

    public func willUpdate(_ dictation: Dictation) {
        guard state.on.contains(.history) else { return }
        book.wish(dictation.id, date: dictation.date, isDeleted: false, at: now())
        outgoing[dictation.id] = named(dictation)
        save()
    }

    public func willDelete(_ id: Dictation.ID) {
        guard state.on.contains(.history) || book.known[id] != nil else { return }
        book.wish(id, date: nil, isDeleted: true, at: now())
        outgoing[id] = nil
        save()
    }

    public func deleted(_ dictations: [Dictation]) { notes.uncount(dictations) }

    public func willDeleteAll(everywhere: Bool) {
        if everywhere, state.on.contains(.history) {
            book.clear(at: now())
            notes.clearNumbers()
        } else if state.on.contains(.history) {
            book.clearedHere = now()
        } else {
            notes.forgetMyDays()
        }
        outgoing = [:]
        save()
    }

    public func willUpdateMeeting(_ id: UUID) {
        guard state.on.contains(.meetings) || meetingBook.known[id] != nil else { return }
        meetingBook.wish(id, isDeleted: false, at: now())
        save()
    }

    public func willDeleteMeeting(_ id: UUID) {
        guard state.on.contains(.meetings) || meetingBook.known[id] != nil else { return }
        meetingBook.wish(id, isDeleted: true, at: now())
        outgoingMeetings.remove(id)
        save()
    }

    public func changed() async {
        guard isStarted, !state.on.isEmpty else { return }
        await sync(fetching: false)
    }

    public func refresh() async {
        guard isStarted else { return }
        guard !state.on.isEmpty || !state.erasing.isEmpty else { return await tell() }
        await sync()
    }

    private func startAgain() {
        state.token = nil
        state.hasFetched = []
        seen = nil
        isRunning = false
    }

    private func forget(_ zone: CloudZone) {
        state.made.remove(zone)
        state.hasFetched.remove(zone)
        switch zone {
        case .shared: notes.change { $0.forgetCloud() }
        case .history: book.forgetCloud()
        case .meetings: meetingBook.known = [:]
        }
    }

    private func save() {
        do {
            try files.write(book, "history")
            try files.write(meetingBook, "meetings")
            try files.write(state, "state")
        } catch {
            unstored = Set(CloudZone.allCases)
        }
    }

    private func sync(fetching: Bool = true) async {
        if let queued {
            queuedFetches = queuedFetches || fetching
            return await queued.value
        }
        queuedFetches = fetching
        let before = running
        let task = Task.detached { [self] in
            await before?.value
            await runQueued()
        }
        (queued, running) = (task, task)
        await task.value
    }

    private func runQueued() async {
        queued = nil
        await run(fetching: queuedFetches)
    }

    private func run(fetching: Bool) async {
        retry?.cancel()
        fetchFailed = false
        account = await cloud.account()
        switch account {
        case .ready(let id):
            if state.account != id, state.account != nil, !state.on.isEmpty || !state.erasing.isEmpty { await leaveOtherAccount() }
            state.account = id
            save()
            await eraseWhatIsLeft()
            if !state.on.isEmpty { await exchange(fetching: fetching) }
        case .signedOut:
            await cloud.stop()
            isRunning = false
        case .notReady: break
        }
        await tell()
        tryLater()
    }

    private func leaveOtherAccount() async {
        await cloud.stop()
        for zone in CloudZone.allCases { forget(zone) }
        state.on = []
        state.asks = []
        state.erasing = []
        state.missingKeys = []
        state.goesOnWithoutKey = false
        state.wasOtherAccount = true
        book = HistoryBook()
        meetingBook = MeetingBook()
        startAgain()
    }

    private func eraseWhatIsLeft() async {
        for zone in state.erasing {
            guard (try? await cloud.erase(zone)) != nil else { continue }
            state.erasing.remove(zone)
            save()
        }
    }

    private func exchange(fetching: Bool) async {
        lookForKeys()
        await lookForMissing()
        if !unstored.isEmpty, await canStore() {
            unstored = []
            startAgain()
        }
        let needsAll = !state.hasFetched.isSuperset(of: state.on)
        if !isRunning {
            isFull = false
            if state.token == nil { seen = [:] }
            await cloud.start(from: state.token, zones: state.on, listener: self)
            isRunning = true
        }
        if fetching || needsAll {
            if needsAll {
                status.isLooking = true
                await tell()
            }
            do {
                try await cloud.fetch()
                finishFetching()
            } catch {
                fetchFailed = true
                isRunning = false
            }
            status.isLooking = false
        }
        guard !fetchFailed else { return }
        await reconcile()
        await reconcileMeetings()
        await push()
    }

    private func finishFetching() {
        if let seen {
            for zone in state.on.subtracting(unstored) {
                let found = seen[zone] ?? []
                switch zone {
                case .shared: notes.change { $0.forgetCloud(except: found) }
                case .history: book.forgetUnseen(found)
                case .meetings: meetingBook.forgetUnseen(found)
                }
            }
        }
        seen = nil
        state.hasFetched = state.on.subtracting(unstored)
        save()
    }

    private func canStore() async -> Bool {
        if unstored.contains(.history), state.on.contains(.history), (try? await history.everything()) == nil { return false }
        if unstored.contains(.meetings), state.on.contains(.meetings), (try? await meetings.stamps()) == nil { return false }
        return true
    }

    private func lookForKeys() {
        guard !state.missingKeys.isEmpty, let found = try? keys.all(), !state.missingKeys.isDisjoint(with: found.map(\.id)) else { return }
        state.missingKeys.subtract(found.map(\.id))
        startAgain()
    }

    private func lookForMissing() async {
        if state.on.contains(.meetings), let mine = try? await meetings.stamps(), meetingBook.isMissing(from: mine) { startAgain() }
        guard state.on.contains(.history), let mine = try? await history.everything() else { return }
        let ids = Set(mine.map(\.id))
        let isMissing = book.known.contains { id, known in
            known.state == .here && !ids.contains(id) && book.wishes[id] == nil && belongsHere(known.date ?? .now)
        }
        if isMissing { startAgain() }
    }

    private func belongsHere(_ date: Date) -> Bool {
        if let days = limitDays, date < now() - Double(days) * 86_400 { return false }
        return keepsNew && date > max(book.cleared ?? .distantPast, book.clearedHere ?? .distantPast)
    }

    private func reconcile() async {
        if let tallies = try? await history.tallies() { notes.count(tallies) }
        guard state.on.contains(.history) else { return }
        guard let mine = try? await history.everything() else { return }
        let gone = mine.filter { dictation in
            if let cleared = book.cleared, dictation.date <= cleared { return true }
            return book.known[dictation.id]?.state == .deleted || book.wishes[dictation.id]?.isDeleted == true
        }
        if !gone.isEmpty {
            try? await history.drop(Set(gone.map(\.id)))
            notes.uncount(gone)
        }
        let dropped = Set(gone.map(\.id))
        if let device = notes.device { book.setLimit(limitDays, for: device, at: now()) }
        let edge = book.cloudEdge(at: now()).map { $0 + 86_400 } ?? .distantPast
        outgoing = [:]
        for dictation in mine where !dropped.contains(dictation.id) {
            let isWished = book.wishes[dictation.id] != nil
            let known = book.known[dictation.id]
            let isNew = (known == nil || known?.state == .closed && known?.isReadable == true && state.goesOnWithoutKey) && dictation.date >= book.sendsFrom ?? .distantPast
            if isWished && known != nil || (isNew || isWished) && dictation.date >= edge { outgoing[dictation.id] = named(dictation) }
        }
        for (id, wish) in book.wishes where !wish.isDeleted && outgoing[id] == nil { book.wishes[id] = nil }
        save()
    }

    private func reconcileMeetings() async {
        guard state.on.contains(.meetings), let mine = try? await meetings.stamps() else { return }
        let gone = Set(mine.keys.filter(meetingBook.isDeleted))
        if !gone.isEmpty { try? await meetings.drop(gone) }
        outgoingMeetings = Set(mine.filter { meetingBook.waits($0.key, $0.value, goesOnWithoutKey: state.goesOnWithoutKey) }.map(\.key))
        for (id, wish) in meetingBook.wishes where !wish.isDeleted && !outgoingMeetings.contains(id) { meetingBook.wishes[id] = nil }
        for id in outgoingMeetings where meetingBook.wishes[id] == nil && meetingBook.known[id] != nil { meetingBook.wish(id, isDeleted: false, at: now()) }
        save()
    }

    private func named(_ dictation: Dictation) -> Dictation {
        guard dictation.origin == nil, let totals = notes.totals else { return dictation }
        return Dictation(
            id: dictation.id, date: dictation.date, text: dictation.text, heard: dictation.heard, spoken: dictation.spoken,
            appName: dictation.appName, appBundleID: dictation.appBundleID, listener: dictation.listener, speakingTime: dictation.speakingTime,
            waitingTime: dictation.waitingTime, origin: totals.origin(of: Tally(dictation))
        )
    }

    private func mayWrite(_ zone: CloudZone) -> Bool {
        state.on.contains(zone) && !state.asks.contains(zone) && state.hasFetched.contains(zone)
    }

    private func push() async {
        var saves: [CloudID] = []
        var removals: [CloudID] = []
        if mayWrite(.shared) {
            let moment = now()
            let (waiting, old) = notes.change { book in
                book.obeyClearing(at: moment)
                return (book.waiting, book.oldMarks(moment))
            }
            let expired = Set(old)
            saves += waiting.filter { !expired.contains($0) }.map { CloudID(.shared, $0) }
            removals += old.map { CloudID(.shared, $0) }
        }
        if mayWrite(.history) || mayWrite(.meetings) { sealing = sealingKey() }
        if mayWrite(.meetings) {
            saves += meetingBook.wishes.filter(\.value.isDeleted).map { CloudID(.meetings, MeetingBook.name($0.key)) }
            if sealing != nil { saves += outgoingMeetings.map { CloudID(.meetings, MeetingBook.name($0)) } }
            removals += meetingBook.oldMarks(now()).map { CloudID(.meetings, MeetingBook.name($0)) }
        }
        if mayWrite(.history) {
            saves += book.plain.waiting.map { CloudID(.history, $0) }
            saves += book.wishes.filter(\.value.isDeleted).map { CloudID(.history, HistoryBook.name($0.key)) }
            if sealing != nil { saves += outgoing.keys.map { CloudID(.history, HistoryBook.name($0)) } }
            let edge = max(book.cloudEdge(at: now()) ?? .distantPast, book.cleared ?? .distantPast)
            let expired = book.known.filter { $0.value.isReadable && $0.value.state != .deleted && ($0.value.date ?? $0.value.changed) <= edge }.map(\.key)
            removals += (expired + book.oldMarks(now())).map { CloudID(.history, HistoryBook.name($0)) }
        }
        guard !saves.isEmpty || !removals.isEmpty else { return }
        await tell()
        do {
            let missing = Set((saves + removals).map(\.zone)).subtracting(state.made)
            if !missing.isEmpty {
                try await cloud.make(missing)
                state.made.formUnion(missing)
                save()
            }
            await cloud.want(saves: saves, removals: removals)
            try await cloud.send()
        } catch {
            fetchFailed = true
        }
    }

    private func sealingKey() -> SharedKey? {
        guard sharesKeychain() != false, let found = try? keys.all() else { return nil }
        if let key = found.min(by: { $0.id < $1.id }) { return key }
        guard state.missingKeys.isEmpty || state.goesOnWithoutKey else { return nil }
        let key = SharedKey()
        guard (try? keys.add(key)) != nil, let saved = try? keys.all(), saved.contains(key) else { return nil }
        return key
    }

    public func content(of id: CloudID) async -> Data? {
        guard mayWrite(id.zone) else { return nil }
        switch id.zone {
        case .shared: return notes.look { $0.entries[id.name]?.envelope.data }
        case .history:
            guard let dictation = HistoryBook.dictation(id.name) else { return book.plain.entries[id.name]?.envelope.data }
            let wish = book.wishes[dictation]
            if let wish, wish.isDeleted { return Envelope(changed: wish.changed, body: nil).data }
            guard let item = outgoing[dictation], let key = sealing, let sealed = try? key.seal(item),
                  let body = try? Plain.encode(HistoryBook.Sealed(key: key.id, sealed: sealed))
            else { return nil }
            return Envelope(changed: wish?.changed ?? book.known[dictation]?.changed ?? item.date, body: body).data
        case .meetings: return await meetingContent(id.name)
        }
    }

    private func meetingContent(_ name: String) async -> Data? {
        guard let id = MeetingBook.meeting(name) else { return nil }
        if let wish = meetingBook.wishes[id], wish.isDeleted { return Envelope(changed: wish.changed, body: nil).data }
        let changed = meetingBook.wishes[id]?.changed ?? meetingBook.time(for: id, at: now())
        guard outgoingMeetings.contains(id), let key = sealing, let text = await meetings.text(of: id), !meetingBook.isDeleted(id),
              let sealed = try? key.seal(text, as: name), let body = try? Plain.encode(HistoryBook.Sealed(key: key.id, sealed: sealed))
        else { return nil }
        sentPrints[id] = MeetingStamp.print(of: text)
        return Envelope(changed: changed, body: body).data
    }

    public func handle(_ event: CloudEvent) async {
        switch event {
        case .state(let token):
            if !notes.isSaved { unstored.insert(.shared) }
            guard unstored.isEmpty else { return }
            state.token = token
            save()
        case .accountChanged: Task { await refresh() }
        case .fetched(let items):
            for item in items {
                seen?[item.id.zone, default: []].insert(item.id.name)
                state.made.insert(item.id.zone)
            }
            await receive(items)
        case .refused(let items):
            await receive(items)
            let again = items.map(\.id).filter(isStillWanted)
            if !again.isEmpty { await cloud.want(saves: again, removals: []) }
        case .removed(let ids): remove(ids, byUs: false)
        case .cleared(let ids): remove(ids, byUs: true)
        case .lost(let zone, let loss):
            guard state.on.contains(zone), state.made.contains(zone) else { return }
            forget(zone)
            if loss == .deleted { state.asks.insert(zone) }
            save()
            await tell()
            if loss == .keysReset { Task { await refresh() } }
        case .saved(let items): sent(items)
        case .full:
            isFull = true
            await tell()
        }
    }

    private func isStillWanted(_ id: CloudID) -> Bool {
        switch id.zone {
        case .shared: return notes.look { $0.waiting.contains(id.name) }
        case .history:
            guard let dictation = HistoryBook.dictation(id.name) else { return book.plain.waiting.contains(id.name) }
            return book.wishes[dictation] != nil || outgoing[dictation] != nil
        case .meetings:
            guard let meeting = MeetingBook.meeting(id.name) else { return false }
            return meetingBook.wishes[meeting] != nil || outgoingMeetings.contains(meeting)
        }
    }

    private func remove(_ ids: [CloudID], byUs: Bool) {
        for id in ids {
            switch id.zone {
            case .shared: notes.change { $0.removedFromCloud(id.name) }
            case .history:
                if let dictation = HistoryBook.dictation(id.name) { book.known[dictation] = nil } else { book.plain.removedFromCloud(id.name) }
            case .meetings: if let meeting = MeetingBook.meeting(id.name) { meetingBook.known[meeting] = nil }
            }
        }
        save()
        guard !byUs else { return }
        Task { await refresh() }
    }

    private func sent(_ items: [CloudItem]) {
        isFull = false
        for item in items {
            guard let envelope = item.content.flatMap(Envelope.init) else { continue }
            switch item.id.zone {
            case .shared: notes.change { $0.sent(item.id.name, envelope) }
            case .history:
                guard let id = HistoryBook.dictation(item.id.name) else {
                    book.plain.sent(item.id.name, envelope)
                    continue
                }
                let date = outgoing[id]?.date ?? book.known[id]?.date
                book.known[id] = .init(changed: envelope.changed, date: date, state: envelope.isDeleted ? .deleted : .here)
                if let wish = book.wishes[id], wish.changed <= envelope.changed { book.wishes[id] = nil }
                if book.wishes[id] == nil { outgoing[id] = nil }
            case .meetings:
                guard let id = MeetingBook.meeting(item.id.name) else { continue }
                let print = envelope.isDeleted ? nil : sentPrints.removeValue(forKey: id)
                meetingBook.known[id] = .init(changed: envelope.changed, print: print, state: envelope.isDeleted ? .deleted : .here)
                if let wish = meetingBook.wishes[id], wish.changed <= envelope.changed { meetingBook.wishes[id] = nil }
                if meetingBook.wishes[id] == nil { outgoingMeetings.remove(id) }
            }
        }
        save()
    }

    private func receive(_ items: [CloudItem]) async {
        let moment = now()
        let shared = items.filter { $0.id.zone == .shared }
        if state.on.contains(.shared), !shared.isEmpty {
            let added = notes.change { book in
                let before = Set(book.words(after: []).map(\.id))
                for item in shared { if let envelope = item.content.flatMap(Envelope.init) { book.receive(item.id.name, envelope) } }
                book.obeyClearing(at: moment)
                book.joinTwins(at: moment)
                return book.words(after: []).count { !before.contains($0.id) }
            }
            status.restoredWords += added
            await app.sharedChanged()
        }
        let written = items.filter { $0.id.zone == .meetings }
        if state.on.contains(.meetings), !written.isEmpty {
            do {
                try await receiveMeetings(written)
                save()
            } catch {
                unstored.insert(.meetings)
            }
        }
        let sealed = items.filter { $0.id.zone == .history }
        guard state.on.contains(.history), !sealed.isEmpty else { return }
        do {
            try await receiveHistory(sealed)
            save()
        } catch {
            unstored.insert(.history)
        }
    }

    private func receiveMeetings(_ items: [CloudItem]) async throws {
        let mine = try await meetings.stamps()
        let found = (try? keys.all()) ?? []
        for item in items {
            guard let id = MeetingBook.meeting(item.id.name) else { continue }
            guard let envelope = item.content.flatMap(Envelope.init), envelope.version <= Envelope.newest else {
                meetingBook.known[id] = .init(changed: .distantPast, state: .closed)
                continue
            }
            if envelope.isDeleted {
                meetingBook.wishes[id] = nil
                outgoingMeetings.remove(id)
                meetingBook.known[id] = .init(changed: envelope.changed, state: .deleted)
                if mine[id] != nil { try await meetings.drop([id]) }
                continue
            }
            let sealed = envelope.body.flatMap { try? JSONDecoder().decode(HistoryBook.Sealed.self, from: $0) }
            guard let sealed, let key = found.first(where: { $0.id == sealed.key }), let text = key.open(sealed.sealed, as: item.id.name) else {
                if let sealed, !found.contains(where: { $0.id == sealed.key }) { state.missingKeys.insert(sealed.key) }
                meetingBook.known[id] = .init(changed: envelope.changed, state: .closed)
                continue
            }
            try await receive(text, as: id, changed: envelope.changed, mine: mine[id])
        }
    }

    private func receive(_ text: Data, as id: UUID, changed: Date, mine: MeetingStamp?) async throws {
        if let wish = meetingBook.wishes[id] {
            if wish.isDeleted || wish.changed > changed {
                meetingBook.known[id] = .init(changed: changed, state: wish.isDeleted ? .away : .here)
                return
            }
        } else if let known = meetingBook.known[id], known.state == .here, known.changed >= changed, mine != nil {
            return
        }
        meetingBook.wishes[id] = nil
        switch try await meetings.keep(text, as: id) {
        case .kept(let print):
            meetingBook.known[id] = .init(changed: changed, print: print, state: .here)
            outgoingMeetings.remove(id)
            if mine == nil { status.restoredMeetings += 1 }
        case .busy: meetingBook.known[id] = .init(changed: changed, state: .here)
        case .unreadable: meetingBook.known[id] = .init(changed: .distantPast, state: .closed)
        }
        guard let wish = meetingBook.wishes[id] else { return }
        if wish.changed <= changed { meetingBook.wishes[id]?.changed = changed + SharedBook.step }
        if wish.isDeleted { try await meetings.drop([id]) }
    }

    private func receiveHistory(_ items: [CloudItem]) async throws {
        let mine = Dictionary(try await history.everything().map { ($0.id, $0) }) { first, _ in first }
        let found = (try? keys.all()) ?? []
        var kept: [UUID: (Dictation, HistoryBook.Known)] = [:]
        var gone: [UUID: Date] = [:]
        for item in items where HistoryBook.dictation(item.id.name) == nil {
            if let envelope = item.content.flatMap(Envelope.init) { book.plain.receive(item.id.name, envelope) }
        }
        if let cleared = book.cleared {
            for dictation in mine.values where dictation.date <= cleared { gone[dictation.id] = cleared }
        }
        for item in items {
            guard let id = HistoryBook.dictation(item.id.name) else { continue }
            guard let envelope = item.content.flatMap(Envelope.init), envelope.version <= Envelope.newest else {
                book.known[id] = .init(changed: .distantPast, date: mine[id]?.date, state: .closed)
                continue
            }
            if envelope.isDeleted {
                book.wishes[id] = nil
                outgoing[id] = nil
                book.known[id] = .init(changed: envelope.changed, date: nil, state: .deleted)
                if mine[id] != nil { gone[id] = envelope.changed }
                continue
            }
            let wish = book.wishes[id]
            let sealed = envelope.body.flatMap { try? JSONDecoder().decode(HistoryBook.Sealed.self, from: $0) }
            guard let sealed, let key = found.first(where: { $0.id == sealed.key }), let dictation = key.open(sealed.sealed, id: id) else {
                if let sealed, !found.contains(where: { $0.id == sealed.key }) { state.missingKeys.insert(sealed.key) }
                book.known[id] = .init(changed: envelope.changed, date: mine[id]?.date, state: .closed)
                continue
            }
            if wish == nil, let known = book.known[id], known.state == .here, known.changed > envelope.changed, mine[id] != nil { continue }
            let isOurs = wish.map { $0.isDeleted || $0.changed > envelope.changed } ?? false
            guard !isOurs else {
                book.known[id] = .init(changed: envelope.changed, date: dictation.date, state: mine[id] == nil ? .away : .here)
                continue
            }
            book.wishes[id] = nil
            outgoing[id] = nil
            if mine[id] != nil || belongsHere(dictation.date) {
                kept[id] = (dictation, .init(changed: envelope.changed, date: dictation.date, state: .here))
            } else {
                book.known[id] = .init(changed: envelope.changed, date: dictation.date, state: .away)
            }
        }
        for id in gone.keys { kept[id] = nil }
        try await store(kept, over: mine)
        if !gone.isEmpty {
            try await history.drop(Set(gone.keys))
            notes.uncount(gone.keys.compactMap { mine[$0] })
        }
    }

    private func store(_ kept: [UUID: (Dictation, HistoryBook.Known)], over mine: [UUID: Dictation]) async throws {
        if mine.isEmpty, !kept.isEmpty, !limitWasChosen, let device = notes.device, let days = book.latestLimit(except: device, at: now()) {
            limitWasChosen = true
            limitDays = days
            await history.adoptLimit(days: days)
        }
        let fresh = kept.values.map(\.0).filter { mine[$0.id] != $0 }
        if !fresh.isEmpty { try await history.keep(fresh) }
        status.restoredDictations += fresh.count { mine[$0.id] == nil }
        for (id, item) in kept { book.known[id] = item.1 }
        let deletedMeanwhile = Set(kept.keys.filter { book.wishes[$0]?.isDeleted == true })
        if !deletedMeanwhile.isEmpty { try await history.drop(deletedMeanwhile) }
    }

    private func tell() async {
        status.shared = part(.shared)
        status.history = part(.history)
        status.meetings = part(.meetings)
        status.isErasing = state.erasing
        status.wasOtherAccount = state.wasOtherAccount
        await report(status)
    }

    private func part(_ zone: CloudZone) -> SyncStatus.Part {
        guard state.on.contains(zone) else { return .off }
        if account == .signedOut { return .signedOut }
        if state.asks.contains(zone) { return .missingFromCloud }
        if zone != .shared, sharesKeychain() == false { return .keychainOff }
        if isFull { return .full }
        guard account != .notReady, state.hasFetched.contains(zone), !fetchFailed, !unstored.contains(zone), !status.isLooking else { return .waiting }
        if zone != .shared, !state.missingKeys.isEmpty, !state.goesOnWithoutKey { return .waitingForKey }
        switch zone {
        case .shared: return notes.look { $0.waiting.isEmpty } ? .upToDate : .waiting
        case .meetings: return outgoingMeetings.isEmpty && meetingBook.wishes.isEmpty ? .upToDate : .waiting
        case .history:
            return outgoing.isEmpty && book.wishes.isEmpty && book.plain.waiting.isEmpty ? .upToDate : .waiting
        }
    }

    private func tryLater() {
        let zones = state.on.subtracting(state.asks)
        let needsMore = zones.contains { [.waiting, .waitingForKey, .keychainOff, .full].contains(part($0)) } || !state.erasing.isEmpty
        guard isStarted, needsMore else { return failures = 0 }
        let wait = pause * (1 << min(failures, 5))
        failures += 1
        retry = Task {
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            Task { await self.refresh() }
        }
    }
}
