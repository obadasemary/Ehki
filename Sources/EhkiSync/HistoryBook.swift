import EhkiLibrary
import Foundation

struct HistoryBook: Codable, Equatable, Sendable {
    struct Known: Codable, Equatable, Sendable {
        enum State: String, Codable { case here, away, deleted, closed }

        var changed: Date
        var date: Date?
        var state: State

        var isReadable: Bool { changed != .distantPast }
    }

    struct Wish: Codable, Equatable, Sendable {
        var changed: Date
        var isDeleted: Bool
    }

    struct Limit: Codable { var days: Int? }

    struct Sealed: Codable {
        var key: String
        var sealed: Data
    }

    static let limitPrefix = "limit-"
    static let clearedName = "history-cleared"
    static let dictationPrefix = "dictation-"
    private static let limitLife = 90.0 * 86_400
    private static let limitRefresh = 7.0 * 86_400

    var known: [UUID: Known] = [:]
    var wishes: [UUID: Wish] = [:]
    var plain = SharedBook()
    var clearedHere: Date?
    var sendsFrom: Date?

    static func name(_ id: UUID) -> String { dictationPrefix + id.uuidString }

    static func dictation(_ name: String) -> UUID? {
        name.hasPrefix(dictationPrefix) ? UUID(uuidString: String(name.dropFirst(dictationPrefix.count))) : nil
    }

    var cleared: Date? {
        plain.entries[Self.clearedName]?.body.flatMap { try? JSONDecoder().decode(Date.self, from: $0) }
    }

    mutating func clear(at now: Date) {
        plain.note(Self.clearedName, try? Plain.encode(now), at: now)
        wishes = [:]
        for id in known.keys where known[id]?.isReadable == false { known[id]?.changed = now }
    }

    mutating func wish(_ id: UUID, date: Date?, isDeleted: Bool, at now: Date) {
        if wishes[id]?.isDeleted == true { return }
        let before = [known[id]?.changed, wishes[id]?.changed, date].compactMap(\.self).max()
        wishes[id] = Wish(changed: before.map { max(now, $0 + SharedBook.step) } ?? now, isDeleted: isDeleted)
    }

    mutating func setLimit(_ days: Int?, for device: String, at now: Date) {
        let name = Self.limitPrefix + device
        let body = try? Plain.encode(Limit(days: days))
        if let entry = plain.entries[name], entry.body == body, entry.changed < now - Self.limitRefresh { plain.drop([name]) }
        plain.note(name, body, at: now)
    }

    private func limits(at now: Date) -> [(device: String, changed: Date, days: Int?)] {
        plain.entries.compactMap { name, entry in
            guard name.hasPrefix(Self.limitPrefix), entry.changed > now - Self.limitLife, let body = entry.body,
                  let limit = try? JSONDecoder().decode(Limit.self, from: body)
            else { return nil }
            return (String(name.dropFirst(Self.limitPrefix.count)), entry.changed, limit.days)
        }
    }

    func cloudEdge(at now: Date) -> Date? {
        limits(at: now).compactMap(\.days).min().map { now - Double($0) * 86_400 }
    }

    func latestLimit(except device: String, at now: Date) -> Int? {
        limits(at: now).filter { $0.device != device }.max { $0.changed < $1.changed }?.days
    }

    func oldMarks(_ now: Date) -> [UUID] {
        known.filter { $0.value.state == .deleted && $0.value.changed < now - SharedBook.markLife }.map(\.key)
    }

    mutating func forgetCloud() {
        known = [:]
        plain.forgetCloud()
    }

    mutating func forgetUnseen(_ seen: Set<String>) {
        known = known.filter { seen.contains(Self.name($0.key)) }
        plain.forgetCloud(except: seen)
    }
}
