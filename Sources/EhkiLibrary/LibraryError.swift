import Foundation

public enum LibraryError: Error, Equatable, Sendable {
    case keyMissing
    case keyDamaged
    case keychain(OSStatus)
    case wrongKey
    case madeByNewerVersion
    case notFound
}
