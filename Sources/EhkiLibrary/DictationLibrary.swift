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

    public init(
        id: UUID = UUID(), date: Date = .now, text: String, heard: String, spoken: String? = nil, appName: String?, appBundleID: String?,
        listener: Listener
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.heard = heard
        self.spoken = spoken
        self.appName = appName
        self.appBundleID = appBundleID
        self.listener = listener
    }
}

public enum HistoryLimit: String, CaseIterable, Sendable {
    case forever
    case thirtyDays
    case off
}

public protocol DictationLibrary: Sendable {
    func add(_ dictation: Dictation) async throws
    func update(_ dictation: Dictation) async throws
    func delete(_ ids: Set<Dictation.ID>) async throws
    func deleteAll() async throws
    func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation]
    func wordCount(since date: Date) async throws -> Int
    func apply(_ limit: HistoryLimit) async throws
}
