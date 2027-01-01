import CryptoKit
import EhkiCore
import Foundation
import Testing
@testable import EhkiLibrary

private struct RecordBeforeTimes: Codable {
    var date: Date
    var text: String
    var heard: String
    var appName: String?
    var appBundleID: String?
    var listener: Listener
}

struct SavedTimesTests {
    private let folder = TestFolder()
    private let key = SymmetricKey(size: .bits256)
    private static let prefix = Data("EHKI".utf8) + [1]

    private func open() throws -> EncryptedLibrary { try EncryptedLibrary(folder: folder.url, key: key) }
    private func context(_ id: UUID) -> Data { Self.prefix + Data("dictation \(id.uuidString)".utf8) }

    private func timed(_ text: String = "محتاجين merge", speaking: Double? = 4.25, waiting: Double? = 0.5) -> Dictation {
        Dictation(
            date: base, text: text, heard: "محتاجين ميرج", appName: "Notes", appBundleID: "com.apple.Notes", listener: .cohere, speakingTime: speaking,
            waitingTime: waiting
        )
    }

    @Test func aRecordFromAnOlderEhkiStillOpens() async throws {
        let id = UUID()
        let json = #"{"date":820000000.5,"text":"محتاجين merge","heard":"محتاجين ميرج","appName":"Notes","listener":"tinyASR"}"#
        let box = try AES.GCM.seal(Data(json.utf8), using: key, authenticating: context(id))
        try FileManager.default.createDirectory(at: folder.items, withIntermediateDirectories: true)
        try (Self.prefix + (try #require(box.combined))).write(to: folder.items.appending(path: "\(id.uuidString).ehki"))
        let library = try open()
        let opened = try #require(try await library.all().first)
        #expect(opened.id == id && opened.text == "محتاجين merge" && opened.appName == "Notes")
        #expect(opened.speakingTime == nil && opened.waitingTime == nil)
        #expect(try await library.unreadableCount() == 0)
        #expect(try await library.tallies().map(\.words) == [2])
    }

    @Test func anOlderEhkiOpensANewRecordWithNothingMissing() async throws {
        let saved = timed()
        try await open().add(saved)
        let data = try Data(contentsOf: folder.file(of: saved))
        #expect(data.starts(with: Self.prefix))
        let box = try AES.GCM.SealedBox(combined: data.dropFirst(Self.prefix.count))
        let old = try JSONDecoder().decode(RecordBeforeTimes.self, from: AES.GCM.open(box, using: key, authenticating: context(saved.id)))
        #expect(old.date == saved.date && old.text == saved.text && old.heard == saved.heard && old.listener == saved.listener)
        #expect(old.appName == saved.appName && old.appBundleID == saved.appBundleID)
        let header = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: folder.url.appending(path: "library.json"))) as? [String: Any])
        #expect(header["version"] as? Int == 1)
    }

    @Test func theTimesAreEncryptedAndComeBack() async throws {
        let saved = timed()
        try await open().add(saved)
        #expect(try await open().all() == [saved])
        #expect(try Data(contentsOf: folder.file(of: saved)).range(of: Data("speakingTime".utf8)) == nil)
    }

    @Test func fixingAWordKeepsTheTimesAndChangesTheCount() async throws {
        let library = try open()
        var saved = timed()
        try await library.add(saved)
        saved.text = "محتاجين نعمل merge"
        try await library.update(saved)
        #expect(try await open().all() == [saved])
        let tally = try #require(try await library.tallies().first)
        #expect(tally.words == 3 && tally.speakingTime == 4.25 && tally.waitingTime == 0.5)
    }

    @Test func aTranslatedDictationIsMeasuredByTheWordsThatWereSaid() async throws {
        let library = try open()
        try await library.add(Dictation(
            date: base, text: "We need to merge this today", heard: "محتاجين نعمل ميرج", spoken: "محتاجين نعمل merge", appName: "Notes",
            appBundleID: nil, listener: .cohere, speakingTime: 60, waitingTime: 2
        ))
        let tallies = try await library.tallies()
        #expect(tallies.map(\.words) == [6] && tallies.map(\.spokenWords) == [3])
        let numbers = Numbers(tallies, period: .all, limit: .forever, now: base, calendar: .current)
        #expect(numbers.words == 6 && numbers.measured?.words == 3 && numbers.measured?.wordsPerMinute == 3)
    }

    @Test func aDictationWithAnImpossibleTimeIsStillSaved() async throws {
        let saved = timed(speaking: .nan, waiting: -.infinity)
        try await open().add(saved)
        #expect(try await open().all() == [saved])
    }

    @Test func deletingLeavesNothingToCount() async throws {
        let library = try open()
        let (first, second) = (timed("one two"), timed("three"))
        try await library.add(first)
        try await library.add(second)
        try await library.delete([first.id])
        #expect(try await library.tallies().map(\.words) == [1])
        try await library.deleteAll()
        #expect(try await library.tallies().isEmpty)
        #expect(try await open().tallies().isEmpty)
        #expect(folder.files().map(\.lastPathComponent) == ["library.json"])
    }
}
