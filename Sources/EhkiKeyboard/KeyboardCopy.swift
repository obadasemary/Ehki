import EhkiCore
import Foundation

public struct KeyboardCopy: Codable, Equatable, Sendable {
    public var words: [Word] = []
    public var packs = Set(WordPack.all.filter(\.startsOn).map(\.id))
    public var writesEnglish = true
    public var language = SpokenLanguage.automatic
    public var listener = Listener.tinyASR
    public var interfaceLanguage: String?
    public var theme: String?
    public var keepsHistory = false

    public init() {}

    public var cleanup: Cleanup {
        Cleanup(words: WordList(own: words, builtIn: WordPack.words(in: writesEnglish ? packs : [])))
    }
}

public struct SharedFolder: Sendable {
    public static let group = "group.com.SamuraiStudios.Ehki"
    public let url: URL?

    public init(_ url: URL?) { self.url = url }

    public static func ofThisGroup() -> SharedFolder {
        SharedFolder(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group))
    }

    private var copy: URL? { url?.appending(path: "keyboard.json") }
    private var visit: URL? { url?.appending(path: "keyboard-opened") }
    var said: URL? { url?.appending(path: "Said", directoryHint: .isDirectory) }

    public func read() -> KeyboardCopy {
        copy.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(KeyboardCopy.self, from: $0) } ?? KeyboardCopy()
    }

    @discardableResult
    public func write(_ new: KeyboardCopy) -> Bool {
        guard let copy, let data = try? JSONEncoder().encode(new) else { return false }
        return (try? data.write(to: copy, options: .atomic)) != nil
    }

    public func noteKeyboardOpened(at date: Date = .now) {
        guard let visit else { return }
        try? Data("\(date.timeIntervalSince1970)".utf8).write(to: visit, options: .atomic)
    }

    public var keyboardOpened: Date? {
        visit.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }
}
