import CryptoKit
import EhkiLibrary
import Foundation

public struct MeetingFiles: Sendable {
    static let logName = "log"

    let folder: URL
    let meeting: UUID
    let key: SymmetricKey

    public var audio: URL { folder.appending(path: "audio", directoryHint: .isDirectory) }
    var record: URL { folder.appending(path: "meeting.ehki", directoryHint: .notDirectory) }
    var log: URL { audio.appending(path: "events.log", directoryHint: .notDirectory) }

    func sound(_ track: Track) -> URL { audio.appending(path: "\(track.rawValue).sound", directoryHint: .notDirectory) }
    func records(_ name: String) -> SealedRecords { SealedRecords(key: key, meeting: meeting, name: name) }

    public func read(_ track: Track) -> MeetingSound { MeetingSound(url: sound(track), records: records(track.rawValue)) }

    private static let cleanName = "me.clean"
    private var clean: URL { audio.appending(path: "\(Self.cleanName).sound", directoryHint: .notDirectory) }

    func withoutEcho(betweenParts: () async throws -> Void) async throws -> MeetingSound {
        let records = records(Self.cleanName)
        try removeClean()
        let writer = try SoundWriter(url: clean, records: records)
        let hadEcho = try await EchoRemover().clean(read(.me), from: read(.others), betweenParts: betweenParts) { try writer.write($0) }
        try writer.close()
        return hadEcho ? MeetingSound(url: clean, records: records) : read(.me)
    }

    func removeClean() throws { if FileManager.default.fileExists(atPath: clean.path) { try FileManager.default.removeItem(at: clean) } }

    public func events() -> [CaptureEvent] { CaptureLog.read(log, records: records(Self.logName)) }

    public func length() -> Double {
        Track.allCases.map { Double((try? read($0).sampleCount) ?? 0) / Sound.rate }.max() ?? 0
    }

    func prepare() throws {
        try LibraryFiles(folder: folder).createFolder(audio)
        var audio = audio
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try audio.setResourceValues(values)
    }
}

public enum MeetingStoreError: Error, Equatable {
    case wrongKey
    case madeByNewerVersion
}

public actor MeetingStore {
    private struct Header: Codable {
        var version: Int
        var keyCheck: Data
    }

    public static let version = 1
    private static let prefix = Data("EHKM".utf8) + [1]

    public nonisolated let folder: URL
    private nonisolated let key: SymmetricKey
    private let files: LibraryFiles
    private var deleted: Set<Meeting.ID> = []

    public init(folder: URL, key: SymmetricKey) throws {
        self.folder = folder
        self.key = key
        files = LibraryFiles(folder: folder)
        let header = folder.appending(path: "meetings.json", directoryHint: .notDirectory)
        let check = LibraryFiles.keyCheck(key)
        if let data = try? Data(contentsOf: header), let saved = try? JSONDecoder().decode(Header.self, from: data) {
            guard saved.version <= Self.version else { throw MeetingStoreError.madeByNewerVersion }
            guard saved.keyCheck == check else { throw MeetingStoreError.wrongKey }
        } else {
            try files.write(JSONEncoder().encode(Header(version: Self.version, keyCheck: check)), to: header)
        }
    }

    public static func setAside(_ folder: URL) throws {
        let aside = folder.deletingLastPathComponent().appending(path: "\(folder.lastPathComponent)-set-aside-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: folder, to: aside)
    }

    public nonisolated func files(of id: Meeting.ID) -> MeetingFiles {
        MeetingFiles(folder: folder.appending(path: id.uuidString, directoryHint: .isDirectory), meeting: id, key: key)
    }

    public func all() throws -> (meetings: [Meeting], unreadable: Int) {
        var found: [Meeting] = []
        var unreadable = 0
        for part in try files.contents(of: folder) {
            guard let id = UUID(uuidString: part.lastPathComponent) else { continue }
            try? files.removeLeftovers(in: part)
            if let meeting = read(id) { found.append(meeting) } else { unreadable += 1 }
        }
        return (found.sorted { $0.started > $1.started }, unreadable)
    }

    public func save(_ meeting: Meeting) throws {
        guard !deleted.contains(meeting.id) else { return }
        let box = try AES.GCM.seal(JSONEncoder().encode(meeting), using: key, authenticating: Self.context(meeting.id))
        guard let sealed = box.combined else { throw SoundError.notOurs }
        try files.write(Self.prefix + sealed, to: files(of: meeting.id).record)
    }

    public func delete(_ id: Meeting.ID) throws {
        deleted.insert(id)
        try files.remove(files(of: id).folder)
    }

    public nonisolated func hasAudio(of id: Meeting.ID) -> Bool { FileManager.default.fileExists(atPath: files(of: id).audio.path) }

    public func deleteAudio(of id: Meeting.ID) throws {
        try files.remove(files(of: id).audio)
    }

    private func read(_ id: Meeting.ID) -> Meeting? {
        guard let data = try? Data(contentsOf: files(of: id).record), data.starts(with: Self.prefix),
              let box = try? AES.GCM.SealedBox(combined: data.dropFirst(Self.prefix.count)),
              let plain = try? AES.GCM.open(box, using: key, authenticating: Self.context(id)),
              let meeting = try? JSONDecoder().decode(Meeting.self, from: plain), meeting.id == id
        else { return nil }
        return meeting
    }

    private static func context(_ id: UUID) -> Data { prefix + Data("meeting \(id.uuidString)".utf8) }
}
