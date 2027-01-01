import CryptoKit
@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import Security
import Synchronization
import Testing

private struct Broken: Error {}

private actor Flaky: DictationLibrary {
    let inside: MemoryLibrary
    private var failing = true
    init(_ items: [Dictation]) { inside = MemoryLibrary(items) }
    func recover() { failing = false }
    private func check() throws { if failing { throw Broken() } }
    func add(_ dictation: Dictation) async throws { await inside.add(dictation) }
    func update(_ dictation: Dictation) async throws {
        try check()
        try await inside.update(dictation)
    }
    func delete(_ ids: Set<Dictation.ID>) async throws {
        try check()
        await inside.delete(ids)
    }
    func deleteAll() async throws {
        try check()
        await inside.deleteAll()
    }
    func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation] {
        await inside.dictations(matching: search, before: date, limit: limit)
    }
    func wordCount(since date: Date) async throws -> Int { await inside.wordCount(since: date) }
    func apply(_ limit: HistoryLimit) async throws { await inside.apply(limit) }
}

private final class Door: Sendable {
    let error = Mutex<(any Error)?>(nil)
    let knocks = Mutex(0)
    let library = MemoryLibrary()
    init(_ error: (any Error)?) { self.error.withLock { $0 = error } }
    func open() throws -> any DictationLibrary {
        knocks.withLock { $0 += 1 }
        if let error = error.withLock({ $0 }) { throw error }
        return library
    }
}

@MainActor
struct HistoryRecoveryTests {
    private func item(_ text: String, secondsAgo: Double = 0) -> Dictation {
        Dictation(date: .now - secondsAgo, text: text, heard: text, appName: nil, appBundleID: nil, listener: .tinyASR)
    }

    private func texts(_ library: MemoryLibrary) async -> [String] {
        await library.dictations(matching: "", before: nil, limit: 99).map(\.text)
    }

    @Test(arguments: [LibraryError.keychain(errSecInteractionNotAllowed), LibraryError.keychain(errSecNotAvailable), Broken()] as [any Error])
    func theNextDictationOpensHistoryAgain(error: any Error) async {
        let door = Door(error)
        let history = History(limit: .forever, open: door.open)
        history.start()
        history.add(item("first", secondsAgo: 1))
        await history.waitUntilDone()
        #expect(history.problem == .cannotOpen)
        #expect(history.unsavedCount == 1)
        door.error.withLock { $0 = nil }
        history.add(item("second"))
        await history.waitUntilDone()
        #expect(history.problem == nil)
        #expect(history.unsavedCount == 0)
        #expect(history.found.map(\.text) == ["second", "first"])
    }

    @Test(arguments: [
        LibraryError.keychain(errSecUserCanceled), .keychain(errSecAuthFailed), .keychain(-1), .keyMissing, .keyDamaged, .wrongKey, .madeByNewerVersion,
    ])
    func aRefusalIsNotAskedAgainUntilThePersonAsks(error: LibraryError) async {
        let door = Door(error)
        let history = History(limit: .forever, open: door.open)
        history.start()
        for number in 0..<5 { history.add(item("\(number)", secondsAgo: 5 - Double(number))) }
        await history.waitUntilDone()
        #expect(door.knocks.withLock { $0 } == 1)
        #expect(history.unsavedCount == 5)
        door.error.withLock { $0 = nil }
        history.tryAgain()
        await history.waitUntilDone()
        #expect(history.unsavedCount == 0)
        #expect(await texts(door.library).count == 5)
    }

    @Test func aFailedFixIsKeptShownAndTriedAgain() async {
        let first = item("old")
        let disk = Flaky([first])
        let history = History(limit: .forever, open: { disk })
        history.start()
        var fixed = first
        fixed.text = "fixed"
        history.update(fixed)
        await history.waitUntilDone()
        #expect(history.problem == .cannotSave)
        #expect(history.hasUnsavedChanges)
        #expect(history.found.map(\.text) == ["fixed"])
        history.tryAgain()
        await history.waitUntilDone()
        #expect(history.problem == .cannotSave)
        #expect(await texts(disk.inside) == ["old"])
        await disk.recover()
        history.tryAgain()
        await history.waitUntilDone()
        #expect(history.problem == nil && !history.hasUnsavedChanges)
        #expect(await texts(disk.inside) == ["fixed"])
    }

    @Test func aSavedDictationDoesNotHideAFailedFix() async {
        let first = item("old", secondsAgo: 1)
        let disk = Flaky([first])
        let history = History(limit: .forever, open: { disk })
        history.start()
        var fixed = first
        fixed.text = "fixed"
        history.update(fixed)
        history.add(item("new"))
        await history.waitUntilDone()
        #expect(history.problem == .cannotSave)
        #expect(await texts(disk.inside) == ["new", "old"])
        await disk.recover()
        history.add(item("newer"))
        await history.waitUntilDone()
        #expect(history.problem == nil)
        #expect(await texts(disk.inside) == ["newer", "new", "fixed"])
    }

    @Test func aFailedDeleteAllNeverTakesWhatIsSaidAfterIt() async {
        let disk = Flaky([item("old", secondsAgo: 9)])
        let history = History(limit: .forever, open: { disk })
        history.start()
        history.deleteAll()
        history.add(item("after"))
        await history.waitUntilDone()
        #expect(history.problem == .cannotSave)
        #expect(history.unsavedCount == 1)
        await disk.recover()
        history.tryAgain()
        await history.waitUntilDone()
        #expect(await texts(disk.inside) == ["after"])
        #expect(history.unsavedCount == 0)
    }

    @Test func deletingADictationThatIsNotSavedYetForgetsIt() async {
        let door = Door(LibraryError.keyMissing)
        let history = History(limit: .forever, open: door.open)
        history.start()
        let one = item("secret")
        history.add(one)
        history.delete(one)
        await history.waitUntilDone()
        #expect(history.unsavedCount == 0)
    }

    private func folders() -> (base: URL, library: URL) {
        let base = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
        return (base, base.appending(path: "Library", directoryHint: .isDirectory))
    }

    private func itemFiles(in folder: URL) -> [URL] {
        (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "ehki" }
    }

    @Test func theUnreadableNoticeGoesAfterDeleteAll() async throws {
        let (base, library) = folders()
        defer { try? FileManager.default.removeItem(at: base) }
        let key = SymmetricKey(size: .bits256)
        try await EncryptedLibrary(folder: library, key: key).add(item("x"))
        try Data("junk".utf8).write(to: library.appending(path: "dictations/\(UUID().uuidString).ehki"))
        let history = History(limit: .forever, open: { try EncryptedLibrary(folder: library, key: key) })
        history.start()
        await history.waitUntilDone()
        #expect(history.unreadable == 1)
        history.deleteAll()
        await history.waitUntilDone()
        #expect(history.unreadable == 0)
    }

    @Test func deleteAllCoversHistoryThatWasSetAside() async throws {
        let (base, library) = folders()
        defer { try? FileManager.default.removeItem(at: base) }
        let key = SymmetricKey(size: .bits256)
        try await EncryptedLibrary(folder: library, key: key).add(item("x"))
        let history = History(
            limit: .forever, open: { try EncryptedLibrary(folder: library, key: key) }, setAside: { try EncryptedLibrary.setAside(library) }
        )
        history.start()
        history.startOver()
        await history.waitUntilDone()
        #expect(itemFiles(in: base).count == 1)
        history.deleteAll()
        await history.waitUntilDone()
        #expect(itemFiles(in: base).isEmpty)
    }

    @Test func deleteAllWorksWithoutTheKey() async throws {
        let (base, library) = folders()
        defer { try? FileManager.default.removeItem(at: base) }
        try await EncryptedLibrary(folder: library, key: SymmetricKey(size: .bits256)).add(item("x"))
        let other = SymmetricKey(size: .bits256)
        let history = History(
            limit: .forever, open: { try EncryptedLibrary(folder: library, key: other) }, setAside: { try EncryptedLibrary.setAside(library) }
        )
        history.start()
        await history.waitUntilDone()
        #expect(history.problem == .lostKey)
        history.deleteAll()
        history.add(item("after"))
        await history.waitUntilDone()
        #expect(history.problem == nil)
        #expect(history.found.map(\.text) == ["after"])
        #expect(itemFiles(in: base).count == 1)
    }
}
