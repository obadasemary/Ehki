import Foundation

public enum CloudZone: String, CaseIterable, Codable, Sendable {
    case shared = "Shared"
    case history = "History"
    case meetings = "Meetings"
}

public struct CloudID: Codable, Hashable, Sendable {
    public let zone: CloudZone
    public let name: String

    public init(_ zone: CloudZone, _ name: String) {
        self.zone = zone
        self.name = name
    }
}

public struct CloudItem: Equatable, Sendable {
    public let id: CloudID
    public let content: Data?

    public init(id: CloudID, content: Data?) {
        self.id = id
        self.content = content
    }
}

public enum CloudAccount: Equatable, Sendable {
    case ready(String)
    case signedOut
    case notReady
}

public enum CloudLoss: Equatable, Sendable {
    case deleted
    case keysReset
}

public enum CloudEvent: Sendable {
    case state(Data)
    case accountChanged
    case fetched([CloudItem])
    case removed([CloudID])
    case lost(CloudZone, CloudLoss)
    case saved([CloudItem])
    case cleared([CloudID])
    case refused([CloudItem])
    case full
}

public protocol CloudListener: AnyObject, Sendable {
    func handle(_ event: CloudEvent) async
    func content(of id: CloudID) async -> Data?
}

public protocol Cloud: Sendable {
    func account() async -> CloudAccount
    func start(from state: Data?, zones: Set<CloudZone>, listener: any CloudListener) async
    func stop() async
    func make(_ zones: Set<CloudZone>) async throws
    func want(saves: [CloudID], removals: [CloudID]) async
    func fetch() async throws
    func send() async throws
    func erase(_ zone: CloudZone) async throws
}

struct Envelope: Codable, Equatable {
    static let newest = 1

    var version = newest
    var changed: Date
    var body: Data?

    var isDeleted: Bool { body == nil }

    init(changed: Date, body: Data?) {
        self.changed = changed
        self.body = body
    }

    init?(_ data: Data) {
        guard let envelope = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = envelope
    }

    var data: Data { (try? Plain.encode(self)) ?? Data() }

    func wins(over other: Envelope) -> Bool {
        if changed != other.changed { return changed > other.changed }
        guard let body, let theirs = other.body else { return body == nil }
        return theirs.lexicographicallyPrecedes(body)
    }
}

enum Plain {
    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
}
