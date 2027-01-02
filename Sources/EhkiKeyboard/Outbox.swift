import CryptoKit
import EhkiCore
import Foundation
import Security

public struct SaidInKeyboard: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let text: String
    public let heard: String
    public let listener: Listener
    public let speakingTime: TimeInterval
    public let waitingTime: TimeInterval

    public init(
        id: UUID = UUID(), date: Date = .now, text: String, heard: String, listener: Listener = .tinyASR, speakingTime: TimeInterval, waitingTime: TimeInterval
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.heard = heard
        self.listener = listener
        self.speakingTime = speakingTime
        self.waitingTime = waitingTime
    }
}

public struct Outbox: Sendable {
    private static let offerName = "offer"
    private static let history = "history"
    private let folder: URL?
    private let key: SymmetricKey?

    public init(_ shared: SharedFolder, key: SymmetricKey?) {
        folder = shared.said
        self.key = key
    }

    @discardableResult
    public func put(_ said: SaidInKeyboard) -> Bool { write(said, as: said.id.uuidString, kind: Self.history) }

    public func waiting() -> [SaidInKeyboard] {
        names(Self.history).compactMap { read($0, kind: Self.history) }.sorted { $0.date < $1.date }
    }

    public func remove(_ ids: Set<UUID>) {
        for id in ids { delete(id.uuidString, kind: Self.history) }
    }

    public func removeAll() {
        guard let folder else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    public var offer: SaidInKeyboard? { read(Self.offerName, kind: Self.offerName) }

    @discardableResult
    public func setOffer(_ said: SaidInKeyboard?) -> Bool {
        guard let said else {
            delete(Self.offerName, kind: Self.offerName)
            return true
        }
        return write(said, as: Self.offerName, kind: Self.offerName)
    }

    private func file(_ name: String, _ kind: String) -> URL? { folder?.appending(path: "\(name).\(kind)") }

    private func names(_ kind: String) -> [String] {
        guard let folder else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == kind }.map { $0.deletingPathExtension().lastPathComponent }
    }

    private func write(_ said: SaidInKeyboard, as name: String, kind: String) -> Bool {
        guard let folder, let key, let file = file(name, kind), let data = try? JSONEncoder().encode(said),
              let sealed = try? AES.GCM.seal(data, using: key, authenticating: Data("\(kind)/\(name)".utf8)).combined
        else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try sealed.write(to: file, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func read(_ name: String, kind: String) -> SaidInKeyboard? {
        guard let key, let file = file(name, kind), let data = try? Data(contentsOf: file), let box = try? AES.GCM.SealedBox(combined: data),
              let open = try? AES.GCM.open(box, using: key, authenticating: Data("\(kind)/\(name)".utf8))
        else { return nil }
        return try? JSONDecoder().decode(SaidInKeyboard.self, from: open)
    }

    private func delete(_ name: String, kind: String) {
        file(name, kind).map { try? FileManager.default.removeItem(at: $0) }
    }
}

public enum OutboxKey {
    private static var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: "com.SamuraiStudios.Ehki.keyboard", kSecAttrAccount: "outbox",
            kSecAttrAccessGroup: SharedFolder.group, kSecUseDataProtectionKeychain: true,
        ]
    }

    public static func load() -> SymmetricKey? {
        if let key = read() { return key }
        let data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        let item: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemAdd(query.merging(item) { $1 } as CFDictionary, nil)
        return read()
    }

    private static func read() -> SymmetricKey? {
        var found: CFTypeRef?
        let wish: [CFString: Any] = [kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]
        guard SecItemCopyMatching(query.merging(wish) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data, data.count == 32
        else { return nil }
        return SymmetricKey(data: data)
    }
}
