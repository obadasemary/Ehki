import CryptoKit
import EhkiEngines
@testable import EhkiMeetings
import Foundation
import Testing

struct StoreTests {
    private let folder = TestFolder()

    private func saved(_ store: MeetingStore, title: String = "اجتماع سري") async throws -> Meeting {
        var meeting = Meeting(title: title, started: .now, length: 5, stage: .ready)
        meeting.lines = [Meeting.Line(id: 1, track: .me, start: 0, end: 4, text: "كلام سري")]
        let call = try TestCall(store.files(of: meeting.id))
        call.run(3)
        call.recorder.finish("person")
        try await store.save(meeting)
        return meeting
    }

    @Test func whatIsSavedComesBackAndIsNotReadable() async throws {
        let meeting = try await saved(MeetingStore(folder: folder.url, key: folder.key))
        let (found, unreadable) = try await MeetingStore(folder: folder.url, key: folder.key).all()
        #expect(found.count == 1 && found[0].lines == meeting.lines && found[0].title == meeting.title && unreadable == 0)
        let walk = try #require(FileManager.default.enumerator(at: folder.url, includingPropertiesForKeys: nil))
        for case let file as URL in walk.allObjects where !file.hasDirectoryPath {
            let data = try Data(contentsOf: file)
            #expect(data.range(of: Data("سري".utf8)) == nil)
            #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
        }
    }

    @Test func anotherKeyIsRefusedAndChangesNothing() async throws {
        _ = try await saved(MeetingStore(folder: folder.url, key: folder.key))
        #expect(throws: MeetingStoreError.wrongKey) { try MeetingStore(folder: folder.url, key: SymmetricKey(size: .bits256)) }
        #expect(try await MeetingStore(folder: folder.url, key: folder.key).all().meetings.count == 1)
    }

    @Test func deletingRemovesEverythingOfOneMeetingOnly() async throws {
        let store = try MeetingStore(folder: folder.url, key: folder.key)
        let first = try await saved(store)
        let second = try await saved(store)
        try await store.delete(first.id)
        #expect(!FileManager.default.fileExists(atPath: store.files(of: first.id).folder.path))
        #expect(try await store.all().meetings.map(\.id) == [second.id])
        try await store.save(first)
        #expect(try await store.all().meetings.count == 1)
    }

    @Test func deletingTheAudioKeepsTheText() async throws {
        let store = try MeetingStore(folder: folder.url, key: folder.key)
        let meeting = try await saved(store)
        try await store.deleteAudio(of: meeting.id)
        #expect(!FileManager.default.fileExists(atPath: store.files(of: meeting.id).audio.path))
        #expect(try await store.all().meetings.first?.lines == meeting.lines)
        try await store.deleteAudio(of: meeting.id)
    }

    @Test func aDamagedMeetingIsCountedAndTheOthersOpen() async throws {
        let store = try MeetingStore(folder: folder.url, key: folder.key)
        let first = try await saved(store)
        _ = try await saved(store)
        try Data("broken".utf8).write(to: store.files(of: first.id).record)
        let (found, unreadable) = try await store.all()
        #expect(found.count == 1 && unreadable == 1)
    }

    @Test func puttingAsideLosesNothing() async throws {
        let parent = folder.url.appending(path: "place")
        let place = parent.appending(path: "Meetings")
        _ = try await saved(MeetingStore(folder: place, key: folder.key))
        try MeetingStore.setAside(place)
        _ = try MeetingStore(folder: place, key: SymmetricKey(size: .bits256))
        let kept = try FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("Meetings-set-aside-") }
        #expect(try await MeetingStore(folder: #require(kept), key: folder.key).all().meetings.count == 1)
    }
}

struct RulesTests {
    private static let second = 16_000.0 / 512
    private let rules = MeetingRules.trial

    private func chances(_ parts: [(seconds: Double, chance: Float)]) -> [Float] {
        parts.flatMap { [Float](repeating: $0.chance, count: Int(($0.seconds * Self.second).rounded())) }
    }

    @Test func longSpeechIsCutIntoPiecesOfTwelveSecondsAtMost() {
        let found = chances([(1, 0.02), (9, 0.99), (0.2, 0.4), (40, 0.99), (1, 0.02)])
        let pieces = rules.pieces(from: found, sampleCount: found.count * 512)
        #expect(pieces.allSatisfy { $0.range.count <= 12 * 16_000 && !$0.range.isEmpty })
        #expect(zip(pieces, pieces.dropFirst()).allSatisfy { $0.range.upperBound == $1.range.lowerBound })
        #expect(abs(Double(pieces[0].range.upperBound) / 16_000 - 10.1) < 0.3)
        #expect(pieces.allSatisfy { !$0.isUnsure })
    }

    @Test func aDoubtfulPieceIsKeptAndMarked() {
        let found = chances([(5, 0.02), (2, 0.8), (8, 0.02), (3, 0.99), (2, 0.02)])
        let pieces = rules.pieces(from: found, sampleCount: found.count * 512)
        #expect(pieces.map(\.isUnsure) == [true, false])
        #expect(SpeechCutter().pieces(from: found, sampleCount: found.count * 512).count == 1)
    }

    @Test func loudSoundWithoutWordsIsShownAndQuietIsNot() {
        let found = chances([(5, 0.99), (8, 0.1), (5, 0.99), (10, 0.1)])
        let levels = zip(found.indices, found).map { index, chance in chance > 0.5 ? Float(-25) : index < 500 ? Float(-28) : Float(-60) }
        let pieces = rules.pieces(from: found, sampleCount: found.count * 512)
        let marks = rules.notWritten(levels: levels, chances: found, pieces: pieces)
        #expect(marks.count == 1)
        #expect(abs(marks[0].lowerBound - 5.2) < 0.3 && abs(marks[0].upperBound - 12.8) < 0.3)
    }

    @Test func aShortCoughIsNotShown() {
        let found = chances([(5, 0.99), (4, 0.1), (1, 0.1), (4, 0.1)])
        let levels = found.indices.map { index in index < 156 ? Float(-25) : (281..<312).contains(index) ? Float(-25) : Float(-70) }
        #expect(rules.notWritten(levels: levels, chances: found, pieces: rules.pieces(from: found, sampleCount: found.count * 512)).isEmpty)
    }
}
