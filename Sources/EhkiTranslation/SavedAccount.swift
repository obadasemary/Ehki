import Foundation
import Security
import Synchronization

struct SavedAccount: Codable, Equatable, Sendable {
    struct Registration: Codable, Equatable, Sendable {
        var clientID: String
        var subject: String?
        var needsConsent = false
    }

    struct Tokens: Codable, Equatable, Sendable {
        var email: String
        var access: String
        var refresh: String
        var expires: Date
    }

    var hostID = "urn:uuid:" + UUID().uuidString.lowercased()
    var registration: Registration?
    var tokens: Tokens?
}

public protocol SecretStore: Sendable {
    func read() throws -> Data?
    func write(_ data: Data) throws
    func delete() throws
}

public struct KeychainFailure: Error, Equatable {
    public let status: OSStatus
}

public struct KeychainSecret: SecretStore {
    private let service: String
    private let label: String

    public init(service: String = "io.github.obadasemary.ehki.chatgpt", label: String = "Ehki ChatGPT sign-in") {
        self.service = service
        self.label = label
    }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "account"]
    }

    public func read() throws -> Data? {
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 } as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        try check(status)
        return found as? Data
    }

    public func write(_ data: Data) throws {
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard status == errSecItemNotFound else { return try check(status) }
        var item = query.merging([kSecAttrLabel: label, kSecValueData: data]) { $1 }
        #if !os(macOS)
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecAttrSynchronizable] = false
        #endif
        try check(SecItemAdd(item as CFDictionary, nil))
    }

    public func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw KeychainFailure(status: status) }
    }
}

public final class MemorySecret: SecretStore {
    private let data = Mutex<Data?>(nil)

    public init() {}
    public func read() -> Data? { data.withLock { $0 } }
    public func write(_ data: Data) { self.data.withLock { $0 = data } }
    public func delete() { data.withLock { $0 = nil } }
}
