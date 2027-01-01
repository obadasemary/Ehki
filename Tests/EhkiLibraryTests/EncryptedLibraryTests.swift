import CryptoKit
import Foundation
import Testing
@testable import EhkiLibrary

final class TestFolder: Sendable {
    let parent = FileManager.default.temporaryDirectory.appending(path: "EhkiLibraryTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    var url: URL { parent.appending(path: "Library", directoryHint: .isDirectory) }
    var items: URL { url.appending(path: "dictations", directoryHint: .isDirectory) }

    deinit { try? FileManager.default.removeItem(at: parent) }

    func files() -> [URL] {
        let found = FileManager.default.enumerator(at: parent, includingPropertiesForKeys: [.isRegularFileKey])
        return (found?.allObjects as? [URL] ?? []).filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
    }

    func itemFiles() -> [URL] { files().filter { $0.deletingLastPathComponent().lastPathComponent == "dictations" } }

    func contents() throws -> [String: Data] {
        try Dictionary(uniqueKeysWithValues: files().map { ($0.path, try Data(contentsOf: $0)) })
    }

    func file(of item: Dictation) throws -> URL {
        try #require(itemFiles().first { $0.lastPathComponent.contains(item.id.uuidString) })
    }
}

let base = Date(timeIntervalSinceReferenceDate: 820_000_000.123456)

func item(_ text: String, heard: String? = nil, at offset: TimeInterval = 0) -> Dictation {
    Dictation(date: base + offset, text: text, heard: heard ?? text, appName: "Notes", appBundleID: "com.apple.Notes", listener: .tinyASR)
}

extension EncryptedLibrary {
    func all(_ search: String = "") async throws -> [Dictation] {
        try await dictations(matching: search, before: nil, limit: .max)
    }
}

struct EncryptedLibraryTests {
    let folder = TestFolder()
    let key = SymmetricKey(size: .bits256)

    func open() throws -> EncryptedLibrary { try EncryptedLibrary(folder: folder.url, key: key) }

    @Test func itemsComeBackExactlyAfterReopening() async throws {
        let saved = [item("الأول", heard: "الاول"), Dictation(date: base + 1, text: "two", heard: "too", appName: nil, appBundleID: nil, listener: .qwenCleo)]
        let library = try open()
        for one in saved { try await library.add(one) }
        #expect(try await library.all() == saved.reversed())
        #expect(try await open().all() == saved.reversed())
    }

    @Test func aTranslatedDictationKeepsAllThree() async throws {
        let one = Dictation(
            date: base, text: "Merge the PR", heard: "اعمل ميرج للبي ار", spoken: "اعمل merge للـ PR", appName: nil, appBundleID: nil, listener: .cohere
        )
        try await open().add(one)
        #expect(try await open().all() == [one])
        for search in ["PR", "ميرج", "اعمل merge"] { #expect(try await open().all(search).count == 1) }
    }

    @Test func historyFromBeforeTranslationStillOpens() async throws {
        let id = UUID()
        let library = try open()
        try await library.add(item("جديد", at: 1))
        let old = #"{"date":1000,"text":"قديم","heard":"قديم","appName":"Notes","listener":"tinyASR"}"#
        let prefix = Data("EHKI".utf8) + [1]
        let box = try AES.GCM.seal(Data(old.utf8), using: key, authenticating: prefix + Data("dictation \(id.uuidString)".utf8))
        try (prefix + box.combined!).write(to: folder.items.appending(path: "\(id.uuidString).ehki"))
        let all = try await open().all()
        #expect(all.map(\.text) == ["جديد", "قديم"])
        #expect(all.last?.spoken == nil)
    }

    @Test func pagesAreNewestFirstWithNothingMissedOrRepeated() async throws {
        let library = try open()
        let saved = (0..<25).map { item("n\($0)", at: Double($0)) }
        for one in saved.shuffled() { try await library.add(one) }
        var pages: [[Dictation]] = []
        var before: Date?
        while true {
            let page = try await library.dictations(matching: "", before: before, limit: 10)
            if page.isEmpty { break }
            pages.append(page)
            before = page.last?.date
        }
        #expect(pages.map(\.count) == [10, 10, 5])
        #expect(pages.flatMap { $0 } == saved.reversed())
        #expect(try await library.dictations(matching: "", before: nil, limit: 0).isEmpty)
    }

    @Test func itemsWithTheSameTimeAreNotLostBetweenPages() async throws {
        let library = try open()
        let same = (0..<3).map { _ in item("same") }
        for one in same + [item("older", at: -1)] { try await library.add(one) }
        let first = try await library.dictations(matching: "", before: nil, limit: 2)
        let second = try await library.dictations(matching: "", before: first.last?.date, limit: 2)
        #expect(Set(first.map(\.id)) == Set(same.map(\.id)))
        #expect(second.map(\.text) == ["older"])
    }

    @Test func searchCoversTheTextAndWhatWasHeard() async throws {
        let library = try open()
        try await library.add(item("عندنا إجتماع مهم في المدرسة بكرة"))
        try await library.add(item("الـ Merge خلص", heard: "الميرج خلص", at: 1))
        #expect(try await library.all("اجتماع").count == 1)
        #expect(try await library.all("بكره مدرسه").count == 1)
        #expect(try await library.all("merge").count == 1)
        #expect(try await library.all("ميرج").count == 1)
        #expect(try await library.all("  ").count == 2)
        #expect(try await library.all("اجتماع merge").isEmpty)
        #expect(try await library.all("Notes").isEmpty)
    }

    @Test func searchIsPagedToo() async throws {
        let library = try open()
        for n in 0..<10 { try await library.add(item(n.isMultiple(of: 2) ? "زوجي \(n)" : "فردي \(n)", at: Double(n))) }
        let first = try await library.dictations(matching: "زوجي", before: nil, limit: 3)
        let second = try await library.dictations(matching: "زوجي", before: first.last?.date, limit: 3)
        #expect((first + second).map(\.text) == ["زوجي 8", "زوجي 6", "زوجي 4", "زوجي 2", "زوجي 0"])
    }

    @Test func fixingAWordReplacesTheTextAndKeepsWhatWasHeard() async throws {
        let library = try open()
        var one = item("محتاجين ميرج")
        try await library.add(one)
        one.text = "محتاجين merge"
        try await library.update(one)
        #expect(try await library.all("merge") == [one])
        #expect(try await open().all() == [one])
        #expect(folder.itemFiles().count == 1)
    }

    @Test func fixingADeletedItemDoesNotBringItBack() async throws {
        let library = try open()
        let one = item("x")
        try await library.add(one)
        try await library.delete([one.id])
        await #expect(throws: LibraryError.notFound) { try await library.update(one) }
        #expect(folder.itemFiles().isEmpty)
    }

    @Test func deletingRemovesTheFiles() async throws {
        let library = try open()
        let items = (0..<4).map { item("n\($0)", at: Double($0)) }
        for one in items { try await library.add(one) }
        try await library.delete([items[0].id, items[2].id, UUID()])
        #expect(try await library.all().map(\.text) == ["n3", "n1"])
        #expect(folder.itemFiles().count == 2)
    }

    @Test func deleteAllRemovesDamagedItemsAndLeavesMeetingsAlone() async throws {
        let library = try open()
        try await library.add(item("x"))
        try Data("junk".utf8).write(to: folder.items.appending(path: "\(UUID()).ehki"))
        try Data("half".utf8).write(to: folder.items.appending(path: "\(UUID()).tmp"))
        let meeting = folder.url.appending(path: "meetings/one")
        try FileManager.default.createDirectory(at: meeting.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("m".utf8).write(to: meeting)
        try await library.deleteAll()
        #expect(folder.itemFiles().isEmpty)
        #expect(try await library.all().isEmpty)
        #expect(try await library.unreadableCount() == 0)
        #expect(FileManager.default.fileExists(atPath: meeting.path))
        try await library.add(item("after"))
        #expect(try await open().all().count == 1)
    }

    @Test func deleteAllRemovesHistoryThatWasSetAside() async throws {
        for text in ["first", "second"] {
            try await open().add(item(text))
            try EncryptedLibrary.setAside(folder.url)
        }
        let library = try open()
        try await library.add(item("now"))
        try await library.deleteAll()
        #expect(folder.itemFiles().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.parent.path) == ["Library"])
    }

    @Test func deleteAllLeavesSetAsideMeetingsAndOtherFilesAlone() async throws {
        try await open().add(item("x"))
        let meeting = folder.url.appending(path: "meetings/one/notes.ehki")
        try FileManager.default.createDirectory(at: meeting.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("m".utf8).write(to: meeting)
        let aside = try EncryptedLibrary.setAside(folder.url)
        let others = ["Models/model.gguf", "words.json", "Library-set-aside-notes/dictations/mine.ehki", "Other-set-aside-\(UUID().uuidString)/dictations/a.ehki"]
            .map { folder.parent.appending(path: $0) }
        for other in others {
            try FileManager.default.createDirectory(at: other.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("o".utf8).write(to: other)
        }
        try await open().deleteAll()
        #expect(FileManager.default.fileExists(atPath: aside.appending(path: "meetings/one/notes.ehki").path))
        #expect(FileManager.default.fileExists(atPath: aside.appending(path: "library.json").path))
        #expect(!FileManager.default.fileExists(atPath: aside.appending(path: "dictations").path))
        for other in others { #expect(FileManager.default.fileExists(atPath: other.path), "\(other.lastPathComponent)") }
    }

    @Test func wordsAreCountedFromADate() async throws {
        let library = try open()
        try await library.add(item("قديم خالص", at: -10))
        try await library.add(item("الـ build خلص", at: 0))
        try await library.add(item("one two three", at: 5))
        #expect(try await library.wordCount(since: base) == 5)
    }

    @Test func nothingReadableIsOnDisk() async throws {
        let library = try open()
        let secret = Dictation(date: base, text: "secret كلمة", heard: "sikrit كلمه", appName: "Safari", appBundleID: "com.apple.Safari", listener: .qwenCleo)
        try await library.add(secret)
        var changed = secret
        changed.text = "secret again"
        try await library.update(changed)
        let words = ["secret", "sikrit", "كلم", "Safari", "apple", "qwen", "heard", "appName"].map { Data($0.utf8) }
        for (path, data) in try folder.contents() {
            for word in words {
                #expect(data.range(of: word) == nil)
                #expect(Data(path.utf8).range(of: word) == nil)
            }
        }
        let item = try folder.file(of: secret)
        #expect(try FileManager.default.attributesOfItem(atPath: item.path)[.posixPermissions] as? Int == 0o600)
        #expect(try FileManager.default.attributesOfItem(atPath: folder.url.path)[.posixPermissions] as? Int == 0o700)
    }
}

struct DamageTests {
    let folder = TestFolder()
    let key = SymmetricKey(size: .bits256)

    func open() throws -> EncryptedLibrary { try EncryptedLibrary(folder: folder.url, key: key) }

    func filled(_ count: Int = 3) async throws -> [Dictation] {
        let library = try open()
        let items = (0..<count).map { item("n\($0)", at: Double($0)) }
        for one in items { try await library.add(one) }
        return items
    }

    @Test(arguments: ["empty", "short", "cut", "flipped", "version", "junk"])
    func aDamagedItemHidesOnlyItself(damage: String) async throws {
        let items = try await filled()
        let file = try folder.file(of: items[1])
        var data = try Data(contentsOf: file)
        switch damage {
        case "empty": data = Data()
        case "short": data = data.prefix(3)
        case "cut": data = data.dropLast(data.count / 2)
        case "flipped": data[data.count / 2] ^= 1
        case "version": data[4] = 99
        default: data = Data((0..<500).map { _ in UInt8.random(in: 0...255) })
        }
        try data.write(to: file)
        let library = try open()
        #expect(try await library.all() == [items[2], items[0]])
        #expect(try await library.unreadableCount() == 1)
        #expect(try Data(contentsOf: file) == data)
    }

    @Test func aFileSwappedWithAnotherIsNotBelieved() async throws {
        let items = try await filled()
        try Data(contentsOf: folder.file(of: items[0])).write(to: folder.file(of: items[1]))
        #expect(try await open().all() == [items[2], items[0]])
    }

    @Test func strangeFilesAreIgnored() async throws {
        let items = try await filled()
        try Data().write(to: folder.items.appending(path: ".DS_Store"))
        try FileManager.default.createDirectory(at: folder.items.appending(path: "\(UUID()).ehki"), withIntermediateDirectories: true)
        #expect(try await open().all() == items.reversed())
    }

    @Test func anInterruptedWriteLosesOnlyThatItem() async throws {
        let items = try await filled()
        let half = try Data(contentsOf: folder.file(of: items[0])).prefix(40)
        let leftover = folder.items.appending(path: "\(UUID()).tmp")
        try half.write(to: leftover)
        let library = try open()
        #expect(try await library.all() == items.reversed())
        #expect(try await library.unreadableCount() == 0)
        #expect(!FileManager.default.fileExists(atPath: leftover.path))
    }

    @Test func aFailedWriteKeepsTheOldTextAndThrows() async throws {
        var items = try await filled()
        let library = try open()
        #expect(try await library.all().count == 3)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.items.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.items.path) }
        let old = items[0]
        items[0].text = "changed"
        let changed = items[0]
        await #expect(throws: (any Error).self) { try await library.update(changed) }
        await #expect(throws: (any Error).self) { try await library.add(item("new", at: 9)) }
        await #expect(throws: (any Error).self) { try await library.delete([old.id]) }
        #expect(try await library.all() == [items[2], items[1], old])
        #expect(try await open().all() == [items[2], items[1], old])
    }

    @Test func aWrongKeyIsRefusedAndChangesNothing() async throws {
        _ = try await filled()
        let before = try folder.contents()
        #expect(throws: LibraryError.wrongKey) { try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256)) }
        #expect(try folder.contents() == before)
    }

    @Test(arguments: [true, false])
    func aLostOrDamagedHeaderIsRepairedOnlyWithTheRightKey(lost: Bool) async throws {
        let items = try await filled()
        let header = folder.url.appending(path: "library.json")
        if lost { try FileManager.default.removeItem(at: header) } else { try Data("{".utf8).write(to: header) }
        let before = try folder.contents()
        #expect(throws: LibraryError.wrongKey) { try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256)) }
        #expect(try folder.contents() == before)
        #expect(try await open().all() == items.reversed())
        #expect(throws: LibraryError.wrongKey) { try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256)) }
    }

    @Test func anEmptyLibraryAcceptsANewKey() async throws {
        _ = try open()
        let library = try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256))
        try await library.add(item("x"))
        #expect(throws: LibraryError.wrongKey) { try open() }
    }

    @Test func meetingsAlsoProtectTheKey() async throws {
        _ = try open()
        let meeting = folder.url.appending(path: "meetings/one/notes.ehki")
        try FileManager.default.createDirectory(at: meeting.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("m".utf8).write(to: meeting)
        #expect(throws: LibraryError.wrongKey) { try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256)) }
        _ = try open()
    }

    @Test func aNewerFormatIsLeftAlone() async throws {
        _ = try await filled()
        let header = folder.url.appending(path: "library.json")
        var fields = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: header)) as? [String: Any])
        fields["version"] = 2
        try JSONSerialization.data(withJSONObject: fields).write(to: header)
        let before = try folder.contents()
        #expect(throws: LibraryError.madeByNewerVersion) { try open() }
        #expect(try folder.contents() == before)
    }

    @Test func startingFreshKeepsTheOldFiles() async throws {
        _ = try await filled()
        let before = try folder.contents().values.map(\.count).sorted()
        let aside = try EncryptedLibrary.setAside(folder.url)
        #expect(aside.deletingLastPathComponent().path == folder.parent.path)
        #expect(!FileManager.default.fileExists(atPath: folder.url.path))
        #expect(try folder.contents().values.map(\.count).sorted() == before)
        #expect(try await EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256)).all().isEmpty)
        #expect(try await EncryptedLibrary(folder: aside, key: key).all().count == 3)
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var time = base
    var now: Date { lock.withLock { time } }
    func advance(days: Double) { lock.withLock { time += days * 86_400 } }
}

struct LimitTests {
    let folder = TestFolder()
    let key = SymmetricKey(size: .bits256)
    let clock = TestClock()

    func open() throws -> EncryptedLibrary { try EncryptedLibrary(folder: folder.url, key: key) { [clock] in clock.now } }

    @Test func thirtyDaysRemovesOnlyWhatIsOlder() async throws {
        let library = try open()
        try await library.add(item("old", at: -31 * 86_400))
        try await library.add(item("recent", at: -29 * 86_400))
        try await library.apply(.thirtyDays)
        #expect(try await library.all().map(\.text) == ["recent"])
        #expect(folder.itemFiles().count == 1)
    }

    @Test(arguments: [(HistoryLimit.ninetyDays, 90.0), (.oneEightyDays, 180), (.year, 365)])
    func aLongerLimitRemovesOnlyWhatIsOlder(limit: HistoryLimit, days: Double) async throws {
        let library = try open()
        try await library.add(item("old", at: -(days + 1) * 86_400))
        try await library.add(item("recent", at: -(days - 1) * 86_400))
        try await library.apply(limit)
        #expect(try await library.all().map(\.text) == ["recent"])
        #expect(try await open().all().map(\.text) == ["recent"])
        #expect(folder.itemFiles().count == 1)
    }

    @Test func itAsksOnlyWhenSomethingMayBeDeleted() {
        #expect(HistoryLimit.ninetyDays.mayDelete(after: .forever))
        #expect(HistoryLimit.ninetyDays.mayDelete(after: .year))
        #expect(HistoryLimit.year.mayDelete(after: .off))
        #expect(!HistoryLimit.ninetyDays.mayDelete(after: .thirtyDays))
        #expect(!HistoryLimit.forever.mayDelete(after: .thirtyDays))
        #expect(!HistoryLimit.off.mayDelete(after: .forever))
    }

    @Test func itemsExpireWhileTheAppStaysOpen() async throws {
        let library = try open()
        try await library.apply(.thirtyDays)
        try await library.add(item("x"))
        #expect(try await library.all().count == 1)
        clock.advance(days: 31)
        #expect(try await library.wordCount(since: .distantPast) == 0)
        #expect(folder.itemFiles().isEmpty)
    }

    @Test func thirtyDaysNeverDeletesWhatItCannotRead() async throws {
        let one = item("x", at: -40 * 86_400)
        try await open().add(one)
        let file = try folder.file(of: one)
        try Data("junk".utf8).write(to: file)
        try await open().apply(.thirtyDays)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func offSavesNothingNewAndKeepsWhatIsThere() async throws {
        let library = try open()
        var old = item("old", at: -90 * 86_400)
        try await library.add(old)
        try await library.apply(.off)
        try await library.add(item("new"))
        #expect(try await library.all().map(\.text) == ["old"])
        #expect(folder.itemFiles().count == 1)
        old.text = "fixed"
        try await library.update(old)
        #expect(try await library.all() == [old])
        try await library.delete([old.id])
        #expect(folder.itemFiles().isEmpty)
        try await library.apply(.forever)
        try await library.add(item("again"))
        #expect(try await library.all().map(\.text) == ["again"])
    }
}

extension LimitTests {
    @Test func theLimitIsRememberedAfterReopening() async throws {
        try await open().add(item("old", at: -40 * 86_400))
        try await open().apply(.off)
        try await open().add(item("new"))
        #expect(try await open().all().map(\.text) == ["old"])
        try await open().apply(.thirtyDays)
        #expect(try await open().all().isEmpty)
        try await open().add(item("x"))
        clock.advance(days: 31)
        #expect(try await open().all().isEmpty)
    }

    @Test func offIsRememberedWhenAnEmptyLibraryGetsANewKey() async throws {
        try await open().apply(.off)
        let library = try EncryptedLibrary(folder: folder.url, key: SymmetricKey(size: .bits256))
        try await library.add(item("x"))
        #expect(folder.itemFiles().isEmpty)
    }
}

struct LibraryKeyTests {
    @Test func aMissingKeyIsNotReplacedWhenThereIsHistory() async throws {
        let folder = TestFolder()
        var store = MemoryKeys()
        let first = try LibraryKey.load(for: folder.url, from: &store)
        #expect(try LibraryKey.load(for: folder.url, from: &store) == first)
        try await EncryptedLibrary(folder: folder.url, key: first).add(item("x"))
        store.data = nil
        #expect(throws: LibraryError.keyMissing) { try LibraryKey.load(for: folder.url, from: &store) }
        #expect(store.data == nil)
        try EncryptedLibrary.setAside(folder.url)
        #expect(try LibraryKey.load(for: folder.url, from: &store) != first)
    }

    @Test func aDamagedKeyIsReportedAndKept() throws {
        var store = MemoryKeys(data: Data([1, 2, 3]))
        #expect(throws: LibraryError.keyDamaged) { try LibraryKey.load(for: TestFolder().url, from: &store) }
        #expect(store.data == Data([1, 2, 3]))
    }

    @Test func aRefusedKeychainIsReported() throws {
        var store = MemoryKeys(failure: .keychain(-25293))
        #expect(throws: LibraryError.keychain(-25293)) { try LibraryKey.load(for: TestFolder().url, from: &store) }
        #expect(store.data == nil)
    }
}

struct MemoryKeys: KeyStore {
    var data: Data?
    var failure: LibraryError?
    func read() throws -> Data? {
        if let failure { throw failure }
        return data
    }
    mutating func create(_ new: Data) throws { data = new }
}

struct SizeTests {
    @Test func tenThousandItemsAreQuickToSearch() async throws {
        let folder = TestFolder()
        let key = SymmetricKey(size: .bits256)
        let words = ["محتاجين", "نعمل", "الـ", "build", "بتاع", "إجتماع", "بكرة", "merge", "المدرسة", "على", "Slack", "خلص", "مستشفى", "أنا"]
        let clock = ContinuousClock()
        _ = try EncryptedLibrary(folder: folder.url, key: key)
        let files = LibraryFiles(folder: folder.url)
        DispatchQueue.concurrentPerform(iterations: 10_000) { n in
            let text = (0..<20).map { words[(n * 7 + $0 * 3) % words.count] }.joined(separator: " ")
            let one = item(n == 17 ? text + " إستثناء" : text, at: Double(n))
            try? SealedDictation.seal(one, key: key).write(to: files.dictation(one.id))
        }
        let library = try EncryptedLibrary(folder: folder.url, key: key)
        var page: [Dictation] = []
        let opening = try await clock.measure { page = try await library.dictations(matching: "", before: nil, limit: 50) }
        #expect(page.count == 50)
        let searching = try await clock.measure { page = try await library.dictations(matching: "استثناء", before: nil, limit: 50) }
        #expect(page.count == 1)
        var total = 0
        let counting = try await clock.measure { total = try await library.wordCount(since: .distantPast) }
        #expect(total > 100_000)
        let adding = try await clock.measure { try await library.add(item("جديد", at: 20_000)) }
        print("10,000 items: add \(adding), open \(opening), search \(searching), count \(counting)")
        #expect(opening < .seconds(5))
        #expect(searching < .milliseconds(200))
    }
}
