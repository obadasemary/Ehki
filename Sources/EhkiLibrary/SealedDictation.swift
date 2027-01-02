import CryptoKit
import EhkiCore
import Foundation

enum SealedDictation {
    private struct Record: Codable {
        var date: Date
        var text: String
        var heard: String
        var spoken: String?
        var appName: String?
        var appBundleID: String?
        var listener: Listener
        var speakingTime: TimeInterval?
        var waitingTime: TimeInterval?
        var origin: Origin?
    }

    private static let prefix = Data("EHKI".utf8) + [1]

    static func seal(_ dictation: Dictation, key: SymmetricKey) throws -> Data {
        try seal(dictation, key: key, authenticating: context(dictation.id))
    }

    static func sealShared(_ dictation: Dictation, key: SymmetricKey) throws -> Data {
        try seal(dictation, key: key, authenticating: sharedContext(dictation.id))
    }

    static func openShared(_ data: Data, id: UUID, key: SymmetricKey) -> Dictation? {
        open(data, id: id, key: key, authenticating: sharedContext(id))
    }

    private static func seal(_ dictation: Dictation, key: SymmetricKey, authenticating context: Data) throws -> Data {
        let record = Record(
            date: dictation.date, text: dictation.text, heard: dictation.heard, spoken: dictation.spoken,
            appName: dictation.appName, appBundleID: dictation.appBundleID, listener: dictation.listener,
            speakingTime: dictation.speakingTime, waitingTime: dictation.waitingTime, origin: dictation.origin
        )
        let box = try AES.GCM.seal(JSONEncoder().encode(record), using: key, authenticating: context)
        guard let sealed = box.combined else { throw CryptoKitError.incorrectParameterSize }
        return prefix + sealed
    }

    static func open(_ file: URL, key: SymmetricKey) -> Dictation? {
        guard file.pathExtension == LibraryFiles.itemExtension,
              let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
              let data = try? Data(contentsOf: file)
        else { return nil }
        return open(data, id: id, key: key, authenticating: context(id))
    }

    private static func open(_ data: Data, id: UUID, key: SymmetricKey, authenticating context: Data) -> Dictation? {
        guard data.starts(with: prefix),
              let box = try? AES.GCM.SealedBox(combined: data.dropFirst(prefix.count)),
              let plain = try? AES.GCM.open(box, using: key, authenticating: context),
              let record = try? JSONDecoder().decode(Record.self, from: plain)
        else { return nil }
        return Dictation(
            id: id, date: record.date, text: record.text, heard: record.heard, spoken: record.spoken,
            appName: record.appName, appBundleID: record.appBundleID, listener: record.listener,
            speakingTime: record.speakingTime, waitingTime: record.waitingTime, origin: record.origin
        )
    }

    private static func sharedContext(_ id: UUID) -> Data {
        prefix + Data("shared dictation \(id.uuidString)".utf8)
    }

    private static func context(_ id: UUID) -> Data {
        prefix + Data("dictation \(id.uuidString)".utf8)
    }
}
