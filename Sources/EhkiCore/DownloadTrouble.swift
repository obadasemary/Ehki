import Foundation

public enum DownloadTrouble: Equatable, Sendable {
    case noSpace
    case damaged
    case stopped
    case notRemoved

    public init?(_ error: any Error) {
        switch error {
        case is CancellationError, URLError.cancelled: return nil
        case ModelStoreError.notEnoughSpace: self = .noSpace
        case ModelStoreError.badChecksum: self = .damaged
        default: self = .stopped
        }
    }
}
