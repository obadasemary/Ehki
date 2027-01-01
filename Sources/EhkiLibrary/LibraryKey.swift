import CryptoKit
import Foundation
import Security

protocol KeyStore {
    func read() throws -> Data?
    mutating func create(_ data: Data) throws
}

public enum LibraryKey {
    public static func load() throws -> SymmetricKey {
        try load(for: EncryptedLibrary.standardFolder)
    }

    public static func load(for folder: URL) throws -> SymmetricKey {
        var store = KeychainKeys(service: "io.github.obadasemary.ehki.library", account: "library-key", label: "Ehki history key")
        return try load(for: folder, from: &store)
    }

    static func load(for folder: URL, from store: inout some KeyStore) throws -> SymmetricKey {
        if let saved = try store.read() { return try key(saved) }
        guard try !LibraryFiles(folder: folder).holdsItems() else { throw LibraryError.keyMissing }
        try store.create(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
        guard let saved = try store.read() else { throw LibraryError.keyMissing }
        return try key(saved)
    }

    private static func key(_ data: Data) throws -> SymmetricKey {
        guard data.count == 32 else { throw LibraryError.keyDamaged }
        return SymmetricKey(data: data)
    }
}

struct KeychainKeys: KeyStore {
    let service: String
    let account: String
    let label: String

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    func read() throws -> Data? {
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 } as CFDictionary, &found)
        switch status {
        case errSecSuccess: return found as? Data ?? Data()
        case errSecItemNotFound: return nil
        default: throw LibraryError.keychain(status)
        }
    }

    mutating func create(_ data: Data) throws {
        let status = SecItemAdd(query.merging([kSecAttrLabel: label, kSecValueData: data]) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecDuplicateItem else { throw LibraryError.keychain(status) }
    }
}
