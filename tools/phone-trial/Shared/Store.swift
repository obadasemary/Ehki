import Foundation
import Security

enum Store {
    static let group = Bundle.main.object(forInfoDictionaryKey: "TrialGroup") as? String ?? ""
    static let service = "ehki.trial"

    private static func query(_ name: String?) -> [CFString: Any] {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccessGroup: group,
            kSecUseDataProtectionKeychain: true,
        ]
        if let name { query[kSecAttrAccount] = name }
        return query
    }

    @discardableResult
    static func set(_ name: String, _ value: String) -> OSStatus {
        let data = Data(value.utf8)
        let status = SecItemUpdate(query(name) as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        var item = query(name)
        item[kSecValueData] = data
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ name: String) -> String? {
        var item = query(name)
        item[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func names() -> [String] {
        var item = query(nil)
        item[kSecReturnAttributes] = true
        item[kSecMatchLimit] = kSecMatchLimitAll
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess, let rows = result as? [[CFString: Any]] else { return [] }
        return rows.compactMap { $0[kSecAttrAccount] as? String }.sorted()
    }

    static func remove(_ name: String) {
        SecItemDelete(query(name) as CFDictionary)
    }

    static func clear() {
        names().forEach(remove)
    }
}

final class Journal {
    static let shared = Journal()
    private let lock = NSLock()
    private let born = Date()
    private let name: String
    private var lines: [String] = []
    private var last = ""

    private init() {
        let kind = Bundle.main.bundleURL.pathExtension == "appex" ? "keyboard" : "app"
        name = "log-\(Int(born.timeIntervalSince1970))-\(kind)-\(getpid())"
    }

    func add(_ line: String) {
        lock.lock()
        lines.append(String(format: "%.1f ", Date().timeIntervalSince(born)) + line)
        save()
        lock.unlock()
        print(line)
    }

    func note(_ line: String) {
        lock.lock()
        last = String(format: "%.1f ", Date().timeIntervalSince(born)) + line
        save()
        lock.unlock()
    }

    private func save() {
        let status = Store.set(name, (lines + ["last " + last]).joined(separator: "\n"))
        if status != errSecSuccess { print("store", status) }
    }

    static func report() -> String {
        Store.names().filter { $0.hasPrefix("log-") }.map { "[\($0.dropFirst(4))]\n\(Store.get($0) ?? "")" }.joined(separator: "\n\n")
    }
}

enum Signal {
    static let begin = "io.github.obadasemary.ehki.trial.begin"
    static let end = "io.github.obadasemary.ehki.trial.end"
    static let ready = "io.github.obadasemary.ehki.trial.ready"
    private static var handlers: [String: () -> Void] = [:]

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }

    static func listen(_ name: String, _ handler: @escaping () -> Void) {
        let first = handlers[name] == nil
        handlers[name] = handler
        guard first else { return }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, name, _, _ in
            guard let name = name?.rawValue as String? else { return }
            DispatchQueue.main.async { Signal.handlers[name]?() }
        }, name as CFString, nil, .deliverImmediately)
    }
}
