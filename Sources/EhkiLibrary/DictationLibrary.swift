import EhkiCore
import Foundation

public struct Dictation: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public var text: String
    public let heard: String
    public var spoken: String?
    public let appName: String?
    public let appBundleID: String?
    public let listener: Listener
    public let speakingTime: TimeInterval?
    public let waitingTime: TimeInterval?

    public init(
        id: UUID = UUID(), date: Date = .now, text: String, heard: String, spoken: String? = nil, appName: String?, appBundleID: String?,
        listener: Listener, speakingTime: TimeInterval? = nil, waitingTime: TimeInterval? = nil
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.heard = heard
        self.spoken = spoken
        self.appName = appName
        self.appBundleID = appBundleID
        self.listener = listener
        self.speakingTime = speakingTime.flatMap(Self.usable)
        self.waitingTime = waitingTime.flatMap(Self.usable)
    }

    private static func usable(_ time: TimeInterval) -> TimeInterval? { time.isFinite && time >= 0 ? time : nil }
}

public enum HistoryLimit: String, CaseIterable, Sendable {
    case forever
    case thirtyDays
    case ninetyDays
    case oneEightyDays
    case year
    case off

    public var days: Int? {
        switch self {
        case .thirtyDays: 30
        case .ninetyDays: 90
        case .oneEightyDays: 180
        case .year: 365
        case .forever, .off: nil
        }
    }

    public func mayDelete(after current: HistoryLimit) -> Bool {
        guard let days else { return false }
        return current.days.map { days < $0 } ?? true
    }
}

public protocol DictationLibrary: Sendable {
    func add(_ dictation: Dictation) async throws
    func update(_ dictation: Dictation) async throws
    func delete(_ ids: Set<Dictation.ID>) async throws
    func deleteAll() async throws
    func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation]
    func wordCount(since date: Date) async throws -> Int
    func tallies() async throws -> [Tally]
    func apply(_ limit: HistoryLimit) async throws
}

extension DictationLibrary {
    public func tallies() async throws -> [Tally] {
        try await dictations(matching: "", before: nil, limit: .max).map(Tally.init)
    }
}
