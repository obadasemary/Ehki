import CryptoKit
import Foundation

package struct LibraryFiles: Sendable {
    static let version = 1
    static let itemExtension = "ehki"
    private static let temporaryExtension = "tmp"

    private struct Header: Codable {
        var version: Int
        var keyCheck: Data
        var limit: String?
    }

    package let folder: URL

    package init(folder: URL) { self.folder = folder }

    var dictations: URL { folder.appending(path: "dictations", directoryHint: .isDirectory) }
    private var header: URL { folder.appending(path: "library.json", directoryHint: .notDirectory) }

    private var setAsidePrefix: String { folder.lastPathComponent + "-set-aside-" }

    func newSetAsideFolder() -> URL {
        folder.deletingLastPathComponent().appending(path: setAsidePrefix + UUID().uuidString, directoryHint: .isDirectory)
    }

    func setAsideFolders() throws -> [URL] {
        try contents(of: folder.deletingLastPathComponent()).filter { other in
            let name = other.lastPathComponent
            return name.hasPrefix(setAsidePrefix) && UUID(uuidString: String(name.dropFirst(setAsidePrefix.count))) != nil
        }
    }

    func dictation(_ id: UUID) -> URL {
        dictations.appending(path: "\(id.uuidString).\(Self.itemExtension)", directoryHint: .notDirectory)
    }

    func prepare(key: SymmetricKey) throws -> HistoryLimit {
        let saved = try savedHeader()
        if let saved, saved.version > Self.version { throw LibraryError.madeByNewerVersion }
        let limit = saved?.limit.flatMap(HistoryLimit.init) ?? .forever
        if saved?.keyCheck != Self.keyCheck(key) {
            guard try !holdsItems() || opensAnyDictation(with: key) else { throw LibraryError.wrongKey }
            try save(limit, key: key)
        }
        try createFolder(dictations)
        return limit
    }

    func save(_ limit: HistoryLimit, key: SymmetricKey) throws {
        try write(JSONEncoder().encode(Header(version: Self.version, keyCheck: Self.keyCheck(key), limit: limit.rawValue)), to: header)
    }

    func holdsItems() throws -> Bool {
        for part in try contents(of: folder) where part.hasDirectoryPath {
            guard let files = FileManager.default.enumerator(at: part, includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where file.pathExtension == Self.itemExtension { return true }
        }
        return false
    }

    package func contents(of folder: URL) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    package func write(_ data: Data, to file: URL) throws {
        let parent = file.deletingLastPathComponent()
        try createFolder(parent)
        let temporary = parent.appending(path: "\(UUID().uuidString).\(Self.temporaryExtension)", directoryHint: .notDirectory)
        let descriptor = open(temporary.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else { throw Self.failure() }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do {
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
            guard rename(temporary.path, file.path) == 0 else { throw Self.failure() }
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    package func remove(_ file: URL) throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch CocoaError.fileNoSuchFile {}
    }

    package func removeLeftovers(in folder: URL) throws {
        for file in try contents(of: folder) where file.pathExtension == Self.temporaryExtension {
            try? remove(file)
        }
    }

    private func savedHeader() throws -> Header? {
        do {
            return try JSONDecoder().decode(Header.self, from: Data(contentsOf: header))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch is DecodingError {
            return nil
        }
    }

    private func opensAnyDictation(with key: SymmetricKey) throws -> Bool {
        try contents(of: dictations).contains { SealedDictation.open($0, key: key) != nil }
    }

    package func createFolder(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    package static func keyCheck(_ key: SymmetricKey) -> Data {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: key, info: Data("Ehki key check".utf8), outputByteCount: 32).withUnsafeBytes { Data($0) }
    }

    private static func failure() -> POSIXError {
        POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
}
