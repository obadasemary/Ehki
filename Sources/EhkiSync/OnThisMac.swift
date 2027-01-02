#if os(macOS)
import EhkiLibrary
import Foundation
import Security

public struct CloudRights: Equatable, Sendable {
    public let container: String
    public let keychainGroup: String

    init?(_ right: (String) -> Any?) {
        guard let services = right("com.apple.developer.icloud-services") as? [String], services.contains("CloudKit"),
              let container = (right("com.apple.developer.icloud-container-identifiers") as? [String])?.first,
              let group = (right("keychain-access-groups") as? [String])?.first
        else { return nil }
        self.container = container
        keychainGroup = group
    }

    public static func ofThisApp() -> CloudRights? {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        return CloudRights { SecTaskCopyValueForEntitlement(task, $0 as CFString, nil) }
    }
}

public enum KeychainSwitch {
    public static func isOn() -> Bool? {
        isOn(in: CFPreferencesCopyAppValue("Accounts" as CFString, "MobileMeAccounts" as CFString))
    }

    static func isOn(in accounts: Any?) -> Bool? {
        guard let accounts = accounts as? [[String: Any]] else { return nil }
        let services = accounts.flatMap { $0["Services"] as? [[String: Any]] ?? [] }
        return services.first { $0["Name"] as? String == "KEYCHAIN_SYNC" }?["Enabled"] as? Bool
    }
}
#endif
