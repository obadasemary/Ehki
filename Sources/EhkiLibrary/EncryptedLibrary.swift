import CryptoKit
import Foundation
import Synchronization

public actor EncryptedLibrary: DictationLibrary {
    public static let standardFolder = URL.applicationSupportDirectory.appending(path: "Ehki/Library", directoryHint: .isDirectory)

    private struct Entry: Sendable {
        let dictation: Dictation
        let searchable: [UInt8]
        let tally: Tally

        init(_ dictation: Dictation) {
            self.dictation = dictation
            searchable = Array(TextRules.folded([dictation.text, dictation.heard, dictation.spoken].compactMap(\.self).joined(separator: "\n")).utf8)
            tally = Tally(dictation)
        }
    }


    private let files: LibraryFiles
    private let key: SymmetricKey
    private let now: @Sendable () -> Date
    private var limit: HistoryLimit
    private var loaded: [Entry]?
    private var unreadable = 0

    public init(folder: URL, key: SymmetricKey) throws {
        try self.init(folder: folder, key: key) { .now }
    }

    init(folder: URL, key: SymmetricKey, now: @escaping @Sendable () -> Date) throws {
        files = LibraryFiles(folder: folder)
        self.key = key
        self.now = now
        limit = try files.prepare(key: key)
    }

    @discardableResult
    public static func setAside(_ folder: URL = standardFolder) throws -> URL {
        let aside = LibraryFiles(folder: folder).newSetAsideFolder()
        try FileManager.default.moveItem(at: folder, to: aside)
        return aside
    }

    public func add(_ dictation: Dictation) async throws {
        guard limit != .off else { return }
        var entries = try current()
        entries.removeAll { $0.dictation.id == dictation.id }
        try save(dictation, in: entries)
    }

    public func update(_ dictation: Dictation) async throws {
        var entries = try current()
        guard let index = entries.firstIndex(where: { $0.dictation.id == dictation.id }) else { throw LibraryError.notFound }
        entries.remove(at: index)
        try save(dictation, in: entries)
    }

    public func keep(_ dictations: [Dictation]) async throws {
        var kept = Dictionary(try current().map { ($0.dictation.id, $0) }) { first, _ in first }
        defer { loaded = kept.values.sorted { $0.dictation.date > $1.dictation.date } }
        for dictation in dictations where limit != .off || kept[dictation.id] != nil {
            try files.write(SealedDictation.seal(dictation, key: key), to: files.dictation(dictation.id))
            kept[dictation.id] = Entry(dictation)
        }
    }

    public func delete(_ ids: Set<Dictation.ID>) async throws {
        try remove(ids, from: current())
    }

    public func deleteAll() async throws {
        loaded = nil
        for file in try files.contents(of: files.dictations) { try files.remove(file) }
        for folder in try files.setAsideFolders() {
            let aside = LibraryFiles(folder: folder)
            try aside.remove(aside.dictations)
            if try !aside.holdsItems() { try aside.remove(folder) }
        }
    }

    public func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation] {
        guard limit > 0 else { return [] }
        let terms = TextRules.folded(search).split(whereSeparator: \.isWhitespace).map { Array($0.utf8) }
        var page: [Dictation] = []
        for entry in try current() {
            if let date, entry.dictation.date >= date { continue }
            if page.count >= limit, entry.dictation.date != page.last?.date { break }
            if terms.allSatisfy({ Self.contains($0, in: entry.searchable) }) { page.append(entry.dictation) }
        }
        return page
    }

    public func wordCount(since date: Date) async throws -> Int {
        try current().prefix { $0.dictation.date >= date }.reduce(0) { $0 + $1.tally.words }
    }

    public func tallies() async throws -> [Tally] {
        try current().map(\.tally)
    }

    public func apply(_ limit: HistoryLimit) async throws {
        self.limit = limit
        try files.save(limit, key: key)
        _ = try current()
    }

    public func unreadableCount() async throws -> Int {
        _ = try current()
        return unreadable
    }

    private func current() throws -> [Entry] {
        let entries = try loaded ?? load()
        guard let days = limit.days else { return entries }
        let oldest = now() - Double(days) * 86_400
        let expired = entries.reversed().prefix { $0.dictation.date < oldest }.map(\.dictation.id)
        guard !expired.isEmpty else { return entries }
        try remove(Set(expired), from: entries)
        return loaded ?? []
    }

    private func load() throws -> [Entry] {
        try files.removeLeftovers(in: files.dictations)
        let found = try files.contents(of: files.dictations).filter { $0.pathExtension == LibraryFiles.itemExtension }
        var entries = Self.read(found, key: key)
        unreadable = found.count - entries.count
        entries.sort { $0.dictation.date > $1.dictation.date }
        loaded = entries
        return entries
    }

    private func save(_ dictation: Dictation, in others: [Entry]) throws {
        try files.write(SealedDictation.seal(dictation, key: key), to: files.dictation(dictation.id))
        var entries = others
        entries.insert(Entry(dictation), at: entries.firstIndex { $0.dictation.date <= dictation.date } ?? entries.endIndex)
        loaded = entries
    }

    private func remove(_ ids: Set<Dictation.ID>, from entries: [Entry]) throws {
        var removed = Set<Dictation.ID>()
        defer { loaded = entries.filter { !removed.contains($0.dictation.id) } }
        for entry in entries where ids.contains(entry.dictation.id) {
            try files.remove(files.dictation(entry.dictation.id))
            removed.insert(entry.dictation.id)
        }
    }

    private static func read(_ files: [URL], key: SymmetricKey) -> [Entry] {
        let entries = Mutex<[Entry]>([])
        let batch = 200
        DispatchQueue.concurrentPerform(iterations: (files.count + batch - 1) / batch) { index in
            let part = files[(index * batch)..<min((index + 1) * batch, files.count)]
            let opened = part.compactMap { file in SealedDictation.open(file, key: key).map(Entry.init) }
            entries.withLock { $0 += opened }
        }
        return entries.withLock { $0 }
    }

    private static func contains(_ term: [UInt8], in text: [UInt8]) -> Bool {
        text.withUnsafeBytes { text in
            term.withUnsafeBytes { memmem(text.baseAddress!, text.count, $0.baseAddress!, $0.count) != nil }
        }
    }
}
