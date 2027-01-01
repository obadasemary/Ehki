import Foundation

public enum StoreError: Error, Equatable {
    case notOurs
    case stillThere(Int)
}

public struct Deleted: Equatable, Sendable {
    public var files: Int
    public var bytes: Int

    public init(files: Int, bytes: Int) {
        self.files = files
        self.bytes = bytes
    }
}

public struct Session: Identifiable, Equatable, Sendable {
    public let folder: URL
    public let info: SessionInfo
    public var id: String { folder.lastPathComponent }
    public func track(_ track: Track) -> URL { folder.appending(path: "\(track.rawValue).wav") }
    public var journal: URL { folder.appending(path: "journal.jsonl") }
}

public struct Store: Sendable {
    public static let marker = ".capture-check"
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func create(_ info: SessionInfo) throws -> Session {
        let files = FileManager.default
        if kind(root) == nil {
            try files.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard files.createFile(atPath: root.appending(path: Self.marker).path, contents: nil) else { throw WaveError.cannotCreate }
            var folder = root
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        }
        try checkOurs()
        let folder = root.appending(path: UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(info).write(to: folder.appending(path: "session.json"))
        return Session(folder: folder, info: info)
    }

    public func sessions() -> [Session] {
        guard (try? checkOurs()) != nil,
              let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        else { return [] }
        return folders.compactMap { folder in
            guard kind(folder) == .typeDirectory, let data = try? Data(contentsOf: folder.appending(path: "session.json")),
                  let info = try? JSONDecoder().decode(SessionInfo.self, from: data)
            else { return nil }
            return Session(folder: folder, info: info)
        }.sorted { $0.info.started < $1.info.started }
    }

    public func contents() -> Deleted {
        guard kind(root) == .typeDirectory, let walk = FileManager.default.enumerator(atPath: root.path) else {
            return Deleted(files: 0, bytes: 0)
        }
        var found = Deleted(files: 0, bytes: 0)
        while let name = walk.nextObject() as? String {
            guard (name as NSString).lastPathComponent != Self.marker, walk.fileAttributes?[.type] as? FileAttributeType != .typeDirectory else {
                continue
            }
            found.files += 1
            found.bytes += (walk.fileAttributes?[.size] as? NSNumber)?.intValue ?? 0
        }
        return found
    }

    @discardableResult
    public func deleteEverything() throws -> Deleted {
        guard kind(root) != nil else { return Deleted(files: 0, bytes: 0) }
        try checkOurs()
        let before = contents()
        try FileManager.default.removeItem(at: root)
        guard kind(root) == nil else { throw StoreError.stillThere(contents().files) }
        return before
    }

    private func checkOurs() throws {
        guard kind(root) == .typeDirectory, kind(root.appending(path: Self.marker)) == .typeRegular else { throw StoreError.notOurs }
    }

    private func kind(_ url: URL) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
    }
}
