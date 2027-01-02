import CryptoKit
import Foundation

public struct MeetingStamp: Equatable, Sendable {
    public let started: Date
    public let print: String?

    public init(started: Date, print: String?) {
        self.started = started
        self.print = print
    }

    public static func print(of text: Data) -> String { Data(SHA256.hash(data: text)).base64EncodedString() }
}

public enum MeetingKept: Equatable, Sendable {
    case kept(print: String)
    case busy
    case unreadable
}

public protocol SharedMeetings: Sendable {
    func stamps() async throws -> [UUID: MeetingStamp]
    func text(of id: UUID) async -> Data?
    func keep(_ text: Data, as id: UUID) async throws -> MeetingKept
    func drop(_ ids: Set<UUID>) async throws
}

struct MeetingBook: Codable, Equatable, Sendable {
    struct Known: Codable, Equatable, Sendable {
        enum State: String, Codable { case here, away, deleted, closed }

        var changed: Date
        var print: String?
        var state: State

        var isReadable: Bool { changed != .distantPast }
    }

    private static let prefix = "meeting-"

    var known: [UUID: Known] = [:]
    var wishes: [UUID: HistoryBook.Wish] = [:]
    var sendsFrom: Date?

    static func name(_ id: UUID) -> String { prefix + id.uuidString }
    static func meeting(_ name: String) -> UUID? { name.hasPrefix(prefix) ? UUID(uuidString: String(name.dropFirst(prefix.count))) : nil }

    mutating func wish(_ id: UUID, isDeleted: Bool, at now: Date) {
        if wishes[id]?.isDeleted == true { return }
        wishes[id] = .init(changed: time(for: id, at: now), isDeleted: isDeleted)
    }

    func time(for id: UUID, at now: Date) -> Date {
        [known[id]?.changed, wishes[id]?.changed].compactMap(\.self).max().map { max(now, $0 + SharedBook.step) } ?? now
    }

    func isMissing(from stamps: [UUID: MeetingStamp]) -> Bool {
        known.contains { $0.value.state == .here && stamps[$0.key] == nil && wishes[$0.key] == nil }
    }

    func isDeleted(_ id: UUID) -> Bool { known[id]?.state == .deleted || wishes[id]?.isDeleted == true }

    func waits(_ id: UUID, _ stamp: MeetingStamp, goesOnWithoutKey: Bool) -> Bool {
        guard let print = stamp.print, !isDeleted(id) else { return false }
        guard let known = known[id] else { return wishes[id] != nil || stamp.started >= sendsFrom ?? .distantPast }
        switch known.state {
        case .here, .away: return known.print != print
        case .closed: return known.isReadable && goesOnWithoutKey
        case .deleted: return false
        }
    }

    func oldMarks(_ now: Date) -> [UUID] {
        known.filter { $0.value.state == .deleted && $0.value.changed < now - SharedBook.markLife }.map(\.key)
    }

    mutating func forgetUnseen(_ seen: Set<String>) { known = known.filter { seen.contains(Self.name($0.key)) } }
}
