import EhkiCore
import EhkiLibrary
import Foundation
import Synchronization

struct SyncFiles: Sendable {
    let folder: URL

    func read<Value: Decodable>(_ type: Value.Type, _ name: String) -> Value? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func write(_ value: some Encodable, _ name: String) throws {
        try LibraryFiles(folder: folder).write(Plain.encode(value), to: url(name))
    }

    private func url(_ name: String) -> URL { folder.appending(path: name + ".json", directoryHint: .notDirectory) }
}

public final class SharedNotes: Sendable {
    private struct Device: Codable {
        var id = UUID().uuidString
        var zone = TimeZone.current.identifier
    }

    private struct Inside {
        var book: SharedBook
        var device: Device?
        var isOn: Bool
        var saveFailed = false
    }

    private let files: SyncFiles
    private let inside: Mutex<Inside>
    private let now: @Sendable () -> Date
    let wasLost: Bool

    public init(folder: URL, now: @escaping @Sendable () -> Date = { .now }) {
        files = SyncFiles(folder: folder)
        self.now = now
        let device = files.read(Device.self, "device")
        let book = files.read(SharedBook.self, "shared")
        wasLost = device != nil && book == nil
        inside = Mutex(Inside(book: book ?? SharedBook(), device: device, isOn: device != nil))
    }

    public var isOn: Bool { inside.withLock { $0.isOn } }
    public var device: String? { inside.withLock { $0.device?.id } }
    public var settings: [String: SharedValue] { inside.withLock { $0.book.settings } }

    public var totals: SharedTotals? {
        inside.withLock { inside in
            inside.device.map { SharedTotals(device: $0.id, zone: TimeZone(identifier: $0.zone) ?? .current, days: inside.book.days) }
        }
    }

    public func origin(of date: Date) -> Origin? {
        device.map { Origin(device: $0, day: DayName.of(date, in: .current)) }
    }

    func turnOn() throws {
        try inside.withLock { inside in
            let device = inside.device ?? Device()
            try files.write(device, "device")
            try files.write(inside.book, "shared")
            inside.device = device
            inside.isOn = true
        }
    }

    @discardableResult
    func change<Result: Sendable>(_ work: (inout SharedBook) -> Result) -> Result {
        inside.withLock { inside in
            let before = inside.book
            let result = work(&inside.book)
            if inside.isOn, inside.book != before || inside.saveFailed {
                do {
                    try files.write(inside.book, "shared")
                    inside.saveFailed = false
                } catch {
                    inside.saveFailed = true
                }
            }
            return result
        }
    }

    var isSaved: Bool { !inside.withLock { $0.saveFailed } }

    func look<Result: Sendable>(_ work: (SharedBook) -> Result) -> Result { inside.withLock { work($0.book) } }

    private func note(_ work: (inout SharedBook, String, TimeZone, Date) -> Void) {
        guard let device = inside.withLock({ $0.device }) else { return }
        let now = now()
        change { work(&$0, device.id, TimeZone(identifier: device.zone) ?? .current, now) }
    }

    public func wordsChanged(from before: [Word], to after: [Word]) {
        note { book, _, _, now in book.wordsChanged(from: before, to: after, at: now) }
    }

    public func settingChanged(_ key: String, to value: SharedValue) {
        note { book, _, _, now in book.settingChanged(key, to: value, at: now) }
    }

    public func meet(words: [Word], settings: [String: SharedValue]) {
        note { book, _, _, now in
            book.meet(words, at: now)
            book.meet(settings)
        }
    }

    public func words(after current: [Word]) -> [Word] {
        isOn ? look { $0.words(after: current) } : current
    }

    public func dictated(_ dictation: Dictation) {
        note { book, device, zone, now in book.countOne(Tally(dictation), for: device, in: zone, at: now) }
    }

    func count(_ tallies: [Tally]) {
        note { book, device, zone, now in book.count(tallies, for: device, in: zone, at: now) }
    }

    func uncount(_ dictations: [Dictation]) {
        note { book, device, zone, now in
            for dictation in dictations { book.uncount(Tally(dictation), for: device, in: zone, at: now) }
        }
    }

    func forgetMyDays() { note { book, device, _, now in book.forgetDays(of: device, at: now) } }

    func clearNumbers() { note { book, _, _, now in book.clearNumbers(at: now) } }
}
