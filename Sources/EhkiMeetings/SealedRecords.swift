import CryptoKit
import Foundation

public enum SoundError: Error, Equatable {
    case notOurs
    case cannotCreate
}

struct SealedRecords: Sendable {
    static let prefix = 4
    static let overhead = 28

    let key: SymmetricKey
    let meeting: UUID
    let name: String

    func seal(_ data: Data, at index: Int) throws -> Data {
        guard let sealed = try AES.GCM.seal(data, using: key, authenticating: context(index)).combined else { throw SoundError.notOurs }
        return withUnsafeBytes(of: UInt32(sealed.count).littleEndian) { Data($0) } + sealed
    }

    func open(_ sealed: Data, at index: Int) -> Data? {
        guard let box = try? AES.GCM.SealedBox(combined: sealed) else { return nil }
        return try? AES.GCM.open(box, using: key, authenticating: context(index))
    }

    static func length(_ data: Data) -> Int? {
        guard data.count >= prefix else { return nil }
        return Int(UInt32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }))
    }

    private func context(_ index: Int) -> Data {
        Data("Ehki meeting 1 \(meeting.uuidString) \(name) \(index)".utf8)
    }

    static func create(_ file: URL) throws -> FileHandle {
        let descriptor = Darwin.open(file.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else { throw SoundError.cannotCreate }
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }
}
