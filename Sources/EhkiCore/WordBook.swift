import Foundation

extension [Word] {
    public mutating func remember(_ written: String, heard: [String], as newID: UUID = UUID()) {
        let written = written.trimmingCharacters(in: .whitespacesAndNewlines)
        var heard = heard.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.uniqueSpellings()
        guard !written.isEmpty, !heard.isEmpty else { return }
        let taken = Set(heard.map(Word.spellingKey))
        for index in indices {
            self[index].heard.removeAll { taken.contains(Word.spellingKey($0)) }
        }
        var id = newID
        if let index = firstIndex(where: { $0.written.lowercased() == written.lowercased() }) {
            id = self[index].id
            heard = self[index].heard + heard
            remove(at: index)
        }
        removeAll { $0.heard.isEmpty }
        insert(Word(id: id, written: written, heard: heard), at: 0)
    }

    public mutating func replace(_ word: Word) {
        let position = firstIndex { $0.id == word.id } ?? 0
        removeAll { $0.id == word.id }
        remember(word.written, heard: word.heard, as: word.id)
        guard let saved = first, position > 0, position < count else { return }
        removeFirst()
        insert(saved, at: position)
    }

    @discardableResult
    public mutating func merge(_ imported: [Word]) -> Int {
        let before = self
        for word in imported.reversed() { remember(word.written, heard: word.heard) }
        let known = Dictionary(before.map { ($0.written, Set($0.heard.map(Word.spellingKey))) }, uniquingKeysWith: { $0.union($1) })
        return count { known[$0.written] != Set($0.heard.map(Word.spellingKey)) }
    }
}

extension [String] {
    fileprivate func uniqueSpellings() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert(Word.spellingKey($0)).inserted }
    }
}

extension Word {
    public static func spellingKey(_ text: String) -> String {
        WordList.key(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public static func encode(_ words: [Word]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(words)
    }

    public static func decode(_ data: Data) throws -> [Word] {
        try JSONDecoder().decode([Entry].self, from: data).map { Word(id: $0.id ?? UUID(), written: $0.written, heard: $0.heard) }
    }

    private struct Entry: Decodable {
        let id: UUID?
        let written: String
        let heard: [String]
    }
}
