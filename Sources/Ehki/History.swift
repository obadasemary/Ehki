import EhkiCore
import EhkiLibrary
import EhkiSync
import Foundation
import Observation
import Security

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

    private struct Change {
        enum Kind {
            case add(Dictation)
            case update(Dictation)
            case delete(Dictation)
            case deleteAll(everywhere: Bool)
            case limit(HistoryLimit)
        }

        let id = UUID()
        let kind: Kind

        var dictation: Dictation.ID? {
            switch kind {
            case let .add(dictation), let .update(dictation), let .delete(dictation): dictation.id
            case .deleteAll, .limit: nil
            }
        }

        var isAdd: Bool { if case .add = kind { true } else { false } }
        var isLimit: Bool { if case .limit = kind { true } else { false } }
    }

    static let pageSize = 50

    private(set) var problem: Problem?
    private(set) var unreadable = 0
    private(set) var latest: Dictation?
    private(set) var today: [Dictation] = []
    private(set) var wordsThisWeek = 0
    private(set) var tallies: [Tally] = []
    private(set) var countedAt = Date.now
    private(set) var found: [Dictation] = []
    private(set) var hasMore = false
    private(set) var hasLoaded = false
    private(set) var limit: HistoryLimit
    private(set) var search = ""

    @ObservationIgnored var sync: Sync?
    @ObservationIgnored var onAdd: ((Dictation) -> Void)?
    private let open: @Sendable () throws -> any DictationLibrary
    private let setAside: @Sendable () throws -> Void
    private let now: () -> Date
    private var library: (any DictationLibrary)?
    private var unsaved: [Change] = []
    private var opensByItself = true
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

    var unsavedCount: Int { unsaved.count(where: \.isAdd) }
    var hasUnsavedChanges: Bool { unsaved.contains { !$0.isAdd && !$0.isLimit } }

    func start() {
        inLine { await $0.reopen() }
    }

    func tryAgain() {
        inLine { history in
            guard history.library != nil else { return await history.reopen() }
            await history.save()
            await history.load()
        }
    }

    func startOver() {
        inLine { await $0.setAsideAndReopen() }
    }

    func add(_ dictation: Dictation) {
        guard limit != .off else { return }
        onAdd?(dictation)
        change(.add(dictation))
    }

    func update(_ dictation: Dictation) {
        change(.update(dictation))
    }

    func delete(_ dictation: Dictation) {
        unsaved.removeAll { $0.dictation == dictation.id }
        change(.delete(dictation))
    }

    func deleteAll(everywhere: Bool = false) {
        unsaved.removeAll { !$0.isLimit }
        change(.deleteAll(everywhere: everywhere))
    }

    func apply(_ limit: HistoryLimit) {
        self.limit = limit
        unsaved.removeAll { $0.isLimit || (limit == .off && $0.isAdd) }
        change(.limit(limit))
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
                history.found += history.withFixes(more)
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

    private func change(_ kind: Change.Kind) {
        unsaved.append(Change(kind: kind))
        inLine { history in
            if history.library == nil {
                if case let .deleteAll(everywhere) = kind, history.problem == .lostKey {
                    await history.sync?.willDeleteAll(everywhere: everywhere)
                    history.tellSync()
                    return await history.setAsideAndReopen()
                }
                guard history.opensByItself else { return }
                return await history.reopen()
            }
            await history.save()
            await history.load()
        }
    }

    private func setAsideAndReopen() async {
        let setAside = setAside
        do {
            try await Task.detached { try setAside() }.value
            await reopen()
        } catch {
            problem = .cannotOpen
        }
    }

    private func reopen() async {
        let open = open
        do {
            let library = try await Task.detached(priority: .utility) { try open() }.value
            try await library.apply(limit)
            self.library = library
            problem = nil
            unsaved.removeAll(where: \.isLimit)
        } catch {
            library = nil
            opensByItself = Self.canOpenWithoutAsking(after: error)
            problem = switch error as? LibraryError {
            case .keyMissing, .wrongKey: .lostKey
            case .madeByNewerVersion: .madeByNewerVersion
            default: .cannotOpen
            }
            hasLoaded = true
            return
        }
        await save()
        await load()
    }

    private static func canOpenWithoutAsking(after error: any Error) -> Bool {
        switch error as? LibraryError {
        case let .keychain(status): [errSecInteractionNotAllowed, errSecNotAvailable].contains(status)
        case nil: true
        default: false
        }
    }

    private func save() async {
        guard let library else { return }
        var failed = Set<Dictation.ID>()
        let hadChanges = unsaved.contains { !$0.isLimit }
        defer { if hadChanges { tellSync() } }
        for change in unsaved where unsaved.contains(where: { $0.id == change.id }) {
            if let dictation = change.dictation, failed.contains(dictation) { continue }
            do {
                switch change.kind {
                case let .add(dictation): try await library.add(dictation)
                case let .update(dictation):
                    await sync?.willUpdate(dictation)
                    try await library.update(dictation)
                case let .delete(dictation):
                    await sync?.willDelete(dictation.id)
                    try await library.delete([dictation.id])
                    await sync?.deleted([dictation])
                case let .deleteAll(everywhere):
                    await sync?.willDeleteAll(everywhere: everywhere)
                    try await library.deleteAll()
                case let .limit(limit): try await library.apply(limit)
                }
                unsaved.removeAll { $0.id == change.id }
            } catch LibraryError.notFound {
                unsaved.removeAll { $0.id == change.id }
            } catch {
                problem = .cannotSave
                if case .deleteAll = change.kind { return }
                if let dictation = change.dictation { failed.insert(dictation) }
            }
        }
        if problem == .cannotSave, unsaved.isEmpty { problem = nil }
    }

    private func tellSync() {
        guard let sync else { return }
        Task { await sync.changed() }
    }

    func inLibrary<Result: Sendable>(_ work: @escaping @MainActor (any DictationLibrary) async throws -> Result) async throws -> Result {
        try await withCheckedThrowingContinuation { answer in
            inLine { history in
                guard let library = history.library else { return answer.resume(throwing: LibraryError.notFound) }
                do {
                    answer.resume(returning: try await work(library))
                } catch {
                    answer.resume(throwing: error)
                }
            }
        }
    }

    func withFixes(_ dictations: [Dictation]) -> [Dictation] {
        var fixes: [Dictation.ID: Dictation] = [:]
        for case let .update(dictation) in unsaved.map(\.kind) { fixes[dictation.id] = dictation }
        return dictations.map { fixes[$0.id] ?? $0 }
    }

    private func load() async {
        guard let library else { return }
        let start = Calendar.current.startOfDay(for: now())
        let week = Calendar.current.dateInterval(of: .weekOfYear, for: now())?.start ?? start
        let search = search
        do {
            let recent = withFixes(try await library.dictations(matching: "", before: nil, limit: Self.pageSize))
            let count = try await library.wordCount(since: week)
            let counted = try await library.tallies()
            let wanted = max(Self.pageSize, found.count)
            let matches = search.isEmpty && wanted <= recent.count
                ? recent : withFixes(try await library.dictations(matching: search, before: nil, limit: wanted))
            unreadable = try await (library as? EncryptedLibrary)?.unreadableCount() ?? 0
            latest = recent.first
            today = recent.filter { $0.date >= start }
            wordsThisWeek = count
            tallies = counted
            countedAt = now()
            hasLoaded = true
            if problem == .cannotRead { problem = unsaved.isEmpty ? nil : .cannotSave }
            guard search == self.search else { return }
            found = matches
            hasMore = matches.count >= wanted
        } catch {
            problem = .cannotRead
        }
    }
}
