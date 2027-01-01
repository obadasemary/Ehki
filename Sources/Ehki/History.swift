import EhkiCore
import EhkiLibrary
import Foundation
import Observation

@MainActor
@Observable
final class History {
    enum Problem: Equatable {
        case cannotOpen
        case lostKey
        case madeByNewerVersion
        case cannotSave
        case cannotRead
    }

    static let pageSize = 50

    private(set) var problem: Problem?
    private(set) var unreadable = 0
    private(set) var latest: Dictation?
    private(set) var today: [Dictation] = []
    private(set) var wordsThisWeek = 0
    private(set) var found: [Dictation] = []
    private(set) var hasMore = false
    private(set) var hasLoaded = false
    private(set) var limit: HistoryLimit
    private(set) var search = ""

    private let open: @Sendable () throws -> any DictationLibrary
    private let setAside: @Sendable () throws -> Void
    private let now: () -> Date
    private var library: (any DictationLibrary)?
    private var unsaved: [Dictation] = []
    private var line: Task<Void, Never>?

    init(
        limit: HistoryLimit,
        open: @escaping @Sendable () throws -> any DictationLibrary,
        setAside: @escaping @Sendable () throws -> Void = {},
        now: @escaping () -> Date = { .now }
    ) {
        self.limit = limit
        self.open = open
        self.setAside = setAside
        self.now = now
    }

    var unsavedCount: Int { unsaved.count }

    func start() {
        inLine { await $0.reopen() }
    }

    func startOver() {
        inLine { history in
            let setAside = history.setAside
            do {
                try await Task.detached { try setAside() }.value
                await history.reopen()
            } catch {
                history.problem = .cannotOpen
            }
        }
    }

    func add(_ dictation: Dictation) {
        guard limit != .off else { return }
        unsaved.append(dictation)
        inLine { history in
            await history.saveUnsaved()
            await history.load()
        }
    }

    func update(_ dictation: Dictation) {
        change { try await $0.update(dictation) }
    }

    func delete(_ dictation: Dictation) {
        unsaved.removeAll { $0.id == dictation.id }
        change { try await $0.delete([dictation.id]) }
    }

    func deleteAll() {
        unsaved = []
        change { try await $0.deleteAll() }
    }

    func apply(_ limit: HistoryLimit) {
        self.limit = limit
        if limit == .off { unsaved = [] }
        change { try await $0.apply(limit) }
    }

    func find(_ search: String) {
        self.search = search
        refresh()
    }

    func loadMore() {
        inLine { history in
            guard history.hasMore, let last = history.found.last, let library = history.library else { return }
            let search = history.search
            do {
                let more = try await library.dictations(matching: search, before: last.date, limit: Self.pageSize)
                guard search == history.search else { return }
                history.found += more
                history.hasMore = more.count >= Self.pageSize
            } catch {
                history.problem = .cannotRead
            }
        }
    }

    func refresh() {
        inLine { await $0.load() }
    }

    func waitUntilDone() async {
        while let current = line {
            await current.value
            if line == current { return }
        }
    }

    private func inLine(_ work: @escaping @MainActor (History) async -> Void) {
        let previous = line
        line = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await work(self)
        }
    }

    private func change(_ work: @escaping @Sendable (any DictationLibrary) async throws -> Void) {
        inLine { history in
            guard let library = history.library else { return }
            do {
                try await work(library)
            } catch LibraryError.notFound {
            } catch {
                history.problem = .cannotSave
            }
            await history.load()
        }
    }

    private func reopen() async {
        let open = open
        do {
            let library = try await Task.detached(priority: .utility) { try open() }.value
            try await library.apply(limit)
            self.library = library
            problem = nil
            unreadable = try await (library as? EncryptedLibrary)?.unreadableCount() ?? 0
        } catch {
            library = nil
            problem = switch error as? LibraryError {
            case .keyMissing, .wrongKey: .lostKey
            case .madeByNewerVersion: .madeByNewerVersion
            default: .cannotOpen
            }
            hasLoaded = true
            return
        }
        await saveUnsaved()
        await load()
    }

    private func saveUnsaved() async {
        guard let library else { return }
        while let next = unsaved.first {
            do {
                try await library.add(next)
                unsaved.removeAll { $0.id == next.id }
                if problem == .cannotSave { problem = nil }
            } catch {
                problem = .cannotSave
                return
            }
        }
    }

    private func load() async {
        guard let library else { return }
        let start = Calendar.current.startOfDay(for: now())
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: now())?.start ?? start
        let search = search
        do {
            let recent = try await library.dictations(matching: "", before: nil, limit: Self.pageSize)
            let count = try await library.wordCount(since: week)
            let wanted = max(Self.pageSize, found.count)
            let matches = search.isEmpty && wanted <= recent.count
                ? recent : try await library.dictations(matching: search, before: nil, limit: wanted)
            latest = recent.first
            today = recent.filter { $0.date >= start }
            wordsThisWeek = count
            hasLoaded = true
            if problem == .cannotRead { problem = nil }
            guard search == self.search else { return }
            found = matches
            hasMore = matches.count >= wanted
        } catch {
            problem = .cannotRead
        }
    }
}
