import CryptoKit
import Foundation
import Security

public struct SharedKey: Equatable, Sendable {
    public let id: String
    let key: SymmetricKey

    public init(_ key: SymmetricKey = SymmetricKey(size: .bits256)) {
        self.key = key
        id = Data(LibraryFiles.keyCheck(key).prefix(16)).map { String(format: "%02x", $0) }.joined()
    }

    public init?(id: String, data: Data) {
        guard data.count == 32 else { return nil }
        self.init(SymmetricKey(data: data))
        guard self.id == id else { return nil }
    }

    public var data: Data { key.withUnsafeBytes { Data($0) } }

    public func seal(_ dictation: Dictation) throws -> Data {
        try SealedDictation.sealShared(dictation, key: key)
    }

    public func open(_ data: Data, id: Dictation.ID) -> Dictation? {
        SealedDictation.openShared(data, id: id, key: key)
    }

    private static let textPrefix = Data("EHKT".utf8) + [1]

    public func seal(_ text: Data, as name: String) throws -> Data {
        guard let sealed = try AES.GCM.seal(text, using: key, authenticating: Self.textPrefix + Data(name.utf8)).combined else {
            throw CryptoKitError.incorrectParameterSize
        }
        return Self.textPrefix + sealed
    }

    public func open(_ data: Data, as name: String) -> Data? {
        guard data.starts(with: Self.textPrefix), let box = try? AES.GCM.SealedBox(combined: data.dropFirst(Self.textPrefix.count)) else { return nil }
        return try? AES.GCM.open(box, using: key, authenticating: Self.textPrefix + Data(name.utf8))
    }
}

public protocol SharedKeys: Sendable {
    func all() throws -> [SharedKey]
    func add(_ key: SharedKey) throws
}

public struct KeychainSharedKeys: SharedKeys {
    private let group: String
    private static let service = "io.github.obadasemary.ehki.shared-history"

    public init(group: String) { self.group = group }

    private var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrAccessGroup: group,
            kSecAttrSynchronizable: true, kSecUseDataProtectionKeychain: true,
        ]
    }

    public func all() throws -> [SharedKey] {
        var found: CFTypeRef?
        let wish: [CFString: Any] = [kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true, kSecReturnData: true]
        let status = SecItemCopyMatching(query.merging(wish) { $1 } as CFDictionary, &found)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess else { throw LibraryError.keychain(status) }
        return (found as? [[CFString: Any]] ?? []).compactMap { item in
            guard let id = item[kSecAttrAccount] as? String, let data = item[kSecValueData] as? Data else { return nil }
            return SharedKey(id: id, data: data)
        }
    }

    public func add(_ key: SharedKey) throws {
        let item: [CFString: Any] = [
            kSecAttrAccount: key.id, kSecAttrLabel: "Ehki shared history key", kSecValueData: key.data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock,
        ]
        let status = SecItemAdd(query.merging(item) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else { throw LibraryError.keychain(status) }
    }
}
