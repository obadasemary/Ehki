import CryptoKit
@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import Synchronization
import Testing

private struct Broken: Error {}

private actor FullDisk: DictationLibrary {
    var isFull = true
    let inside = MemoryLibrary()
    func makeRoom() { isFull = false }
    func add(_ dictation: Dictation) async throws {
        if isFull { throw Broken() }
        await inside.add(dictation)
    }
    func update(_ dictation: Dictation) async throws { try await inside.update(dictation) }
    func delete(_ ids: Set<Dictation.ID>) async throws { await inside.delete(ids) }
    func deleteAll() async throws { await inside.deleteAll() }
    func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation] {
        await inside.dictations(matching: search, before: date, limit: limit)
    }
    func wordCount(since date: Date) async throws -> Int { await inside.wordCount(since: date) }
    func apply(_ limit: HistoryLimit) async throws { await inside.apply(limit) }
}

@MainActor
struct HistoryTests {
    private let noon = Calendar.current.startOfDay(for: .now) + 43_200

    private func item(_ text: String, heard: String? = nil, minutesAgo: Double = 0) -> Dictation {
        Dictation(date: noon - minutesAgo * 60, text: text, heard: heard ?? text, appName: "Notes", appBundleID: nil, listener: .tinyASR)
    }

    private func history(_ library: any DictationLibrary, limit: HistoryLimit = .forever) -> History {
        let noon = noon
        return History(limit: limit, open: { library }, now: { noon })
    }

    @Test func whatIsSaidAppears() async {
        let history = history(MemoryLibrary())
        history.start()
        history.add(item("صباح الخير يا سارة"))
        await history.waitUntilDone()
        #expect(history.today.map(\.text) == ["صباح الخير يا سارة"])
        #expect(history.latest?.text == "صباح الخير يا سارة")
        #expect(history.wordsThisWeek == 4)
        #expect(history.problem == nil)
    }

    @Test func yesterdayIsNotToday() async {
        let history = history(MemoryLibrary([item("old", minutesAgo: 24 * 60), item("new")]))
        history.start()
        await history.waitUntilDone()
        #expect(history.today.map(\.text) == ["new"])
        #expect(history.found.map(\.text) == ["new", "old"])
    }

    @Test func whatWasSaidWhileStorageWasClosedIsSavedLater() async {
        let works = Mutex(false)
        let shared = MemoryLibrary()
        let history = History(limit: .forever, open: {
            guard works.withLock({ $0 }) else { throw Broken() }
            return shared
        })
        history.start()
        history.add(item("keep me"))
        await history.waitUntilDone()
        #expect(history.problem == .cannotOpen)
        #expect(history.unsavedCount == 1)
        works.withLock { $0 = true }
        history.start()
        await history.waitUntilDone()
        #expect(history.problem == nil)
        #expect(history.unsavedCount == 0)
        #expect(await shared.dictations(matching: "", before: nil, limit: 9).map(\.text) == ["keep me"])
    }

    @Test func aFailedSaveIsReportedAndTriedAgain() async {
        let disk = FullDisk()
        let history = history(disk)
        history.start()
        history.add(item("first", minutesAgo: 1))
        await history.waitUntilDone()
        #expect(history.problem == .cannotSave)
        await disk.makeRoom()
        history.add(item("second"))
        await history.waitUntilDone()
        #expect(history.problem == nil)
        #expect(history.found.map(\.text) == ["second", "first"])
    }

    @Test(arguments: [
        (LibraryError.keyMissing, History.Problem.lostKey), (.wrongKey, .lostKey), (.keyDamaged, .cannotOpen), (.keychain(-25308), .cannotOpen),
        (.madeByNewerVersion, .madeByNewerVersion),
    ])
    func eachStorageProblemHasItsOwnNotice(error: LibraryError, problem: History.Problem) async {
        let history = History(limit: .forever, open: { throw error })
        history.start()
        await history.waitUntilDone()
        #expect(history.problem == problem)
    }

    @Test func offKeepsNothingNew() async {
        let library = MemoryLibrary([item("before", minutesAgo: 5)])
        let history = history(library)
        history.start()
        history.apply(.off)
        history.add(item("after"))
        await history.waitUntilDone()
        #expect(history.found.map(\.text) == ["before"])
        #expect(history.unsavedCount == 0)
    }

    @Test func pagesJoinWithoutGaps() async {
        let history = history(MemoryLibrary((0..<120).map { item("\($0)", minutesAgo: Double($0)) }))
        history.start()
        await history.waitUntilDone()
        #expect(history.found.count == 50 && history.hasMore)
        history.loadMore()
        history.loadMore()
        await history.waitUntilDone()
        #expect(history.found.map(\.text) == (0..<120).map(String.init))
        #expect(!history.hasMore)
    }

    @Test func theRealStorageFindsFixesAndDeletes() async throws {
        let folder = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let noon = noon
        let history = History(limit: .forever, open: { try EncryptedLibrary(folder: folder, key: key) }, now: { noon })
        history.start()
        let first = item("عندنا إجتماع بكرة", minutesAgo: 2)
        let second = item("هعمل ديبلوي", minutesAgo: 1)
        history.add(first)
        history.add(second)
        history.find("اجتماع")
        await history.waitUntilDone()
        #expect(history.found.map(\.id) == [first.id])
        var fixed = second
        fixed.text = "هعمل deploy"
        history.update(fixed)
        history.find("")
        await history.waitUntilDone()
        #expect(history.found.map(\.text) == ["هعمل deploy", "عندنا إجتماع بكرة"])
        history.delete(first)
        history.update(first)
        await history.waitUntilDone()
        #expect(history.found.map(\.id) == [second.id])
        #expect(history.problem == nil)
        history.deleteAll()
        await history.waitUntilDone()
        #expect(history.found.isEmpty && history.latest == nil)
    }

    @Test func theNumbersFollowEveryChange() async {
        let history = history(MemoryLibrary())
        history.start()
        let first = item("one two three", minutesAgo: 2)
        history.add(first)
        history.add(item("four", minutesAgo: 1))
        await history.waitUntilDone()
        #expect(history.tallies.map(\.words) == [1, 3])
        #expect(history.countedAt == noon)
        history.delete(first)
        await history.waitUntilDone()
        #expect(history.tallies.map(\.words) == [1])
        history.apply(.off)
        history.add(item("not kept"))
        await history.waitUntilDone()
        #expect(history.tallies.map(\.words) == [1])
        history.deleteAll()
        await history.waitUntilDone()
        #expect(history.tallies.isEmpty)
    }
}
