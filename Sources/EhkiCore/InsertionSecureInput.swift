import Foundation

public enum InsertionSecureInput: Equatable, Sendable {
    case off
    case on(owner: InsertionProcess?)

    public func blocks(_ target: InsertionProcess) -> Bool {
        guard case let .on(owner) = self else { return false }
        guard let owner else { return true }
        if owner.pid == target.pid { return true }
        guard let ownerApp = owner.outermostApp, let targetApp = target.outermostApp,
              !ownerApp.hasSuffix("/loginwindow")
        else { return true }
        return ownerApp == targetApp
    }
}
