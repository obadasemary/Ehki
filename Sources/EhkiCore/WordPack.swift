public struct WordPack: Identifiable, Sendable {
    public enum ID: String, CaseIterable, Codable, Sendable {
        case developer
        case work
        case design
    }

    public let id: ID
    public let words: [Word]
    public let startsOn: Bool

    public static let all = [
        WordPack(id: .developer, words: BuiltInWords.developer, startsOn: true),
        WordPack(id: .work, words: BuiltInWords.work, startsOn: true),
        WordPack(id: .design, words: BuiltInWords.design, startsOn: false),
    ]

    public static func words(in chosen: Set<ID>) -> [Word] {
        all.filter { chosen.contains($0.id) }.flatMap(\.words)
    }
}
