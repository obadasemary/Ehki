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
    }

    private static let prefix = Data("EHKI".utf8) + [1]

    static func seal(_ dictation: Dictation, key: SymmetricKey) throws -> Data {
        let record = Record(
            date: dictation.date, text: dictation.text, heard: dictation.heard, spoken: dictation.spoken,
            appName: dictation.appName, appBundleID: dictation.appBundleID, listener: dictation.listener,
            speakingTime: dictation.speakingTime, waitingTime: dictation.waitingTime
        )
        let box = try AES.GCM.seal(JSONEncoder().encode(record), using: key, authenticating: context(dictation.id))
        guard let sealed = box.combined else { throw CryptoKitError.incorrectParameterSize }
        return prefix + sealed
    }

    static func open(_ file: URL, key: SymmetricKey) -> Dictation? {
        guard file.pathExtension == LibraryFiles.itemExtension,
              let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
              let data = try? Data(contentsOf: file), data.starts(with: prefix),
              let box = try? AES.GCM.SealedBox(combined: data.dropFirst(prefix.count)),
              let plain = try? AES.GCM.open(box, using: key, authenticating: context(id)),
              let record = try? JSONDecoder().decode(Record.self, from: plain)
        else { return nil }
        return Dictation(
            id: id, date: record.date, text: record.text, heard: record.heard, spoken: record.spoken,
            appName: record.appName, appBundleID: record.appBundleID, listener: record.listener,
            speakingTime: record.speakingTime, waitingTime: record.waitingTime
        )
    }

    private static func context(_ id: UUID) -> Data {
        prefix + Data("dictation \(id.uuidString)".utf8)
    }
}
