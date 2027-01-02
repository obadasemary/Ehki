import AppKit
import EhkiCore
import EhkiEngines
import EhkiMeetings
import EhkiSync
import Observation

@MainActor
@Observable
final class Meetings {
    enum Setup: Equatable {
        case needed
        case trying
        case ready
    }

    enum SetupProblem: Equatable {
        case microphoneNotAllowed
        case microphoneSilent
        case othersNotAllowed
        case othersNotHeard
        case unanswered
    }

    enum Problem: Equatable {
        case cannotOpen
        case lostKey
        case madeByNewerVersion
        case cannotSave
        case cannotStart
        case diskFull
    }

    private(set) var all: [Meeting] = []
    private(set) var unreadable = 0
    private(set) var hasLoaded = false
    private(set) var problem: Problem?
    private(set) var setup: Setup
    private(set) var setupProblem: SetupProblem?
    private(set) var current: Meeting?
    private(set) var live = LiveMeeting()
    private(set) var isOtherSideRefused = false
    private(set) var pausedBySleep = false
    private(set) var isStopping = false
    private(set) var writing: (id: Meeting.ID, part: Double)?
    private(set) var writingNotes: [Meeting.ID: Double] = [:]
    private(set) var notesProblems: [Meeting.ID: TranslationProblem] = [:]
    var notesWriter: TranslatorID? { didSet { place.defaults.set(notesWriter?.rawValue, forKey: "notesAccount") } }

    @ObservationIgnored private unowned let model: AppModel
    @ObservationIgnored var sync: Sync?
    private let place: Place
    private let sound: any CaptureSource
    private let rules = MeetingRules.trial
    private let now: () -> Date
    private var store: MeetingStore?
    private var recorder: MeetingRecorder?
    private var capture: (any Capturing)?
    private var closing: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var writer: Task<Void, Never>?
    private var notes: [Meeting.ID: Task<Void, Never>] = [:]
    private var looks = 0
    @ObservationIgnored private var stamped: [UUID: (meeting: Meeting, stamp: MeetingStamp)] = [:]
    private var isDictating = false
    private var isQuitting = false
    private var activity: (any NSObjectProtocol)?

    init(model: AppModel, now: @escaping () -> Date = { .now }) {
        self.model = model
        self.now = now
        place = model.place
        sound = place.callSound
        setup = place.defaults.bool(forKey: "meetingsAreReady") ? .ready : .needed
        notesWriter = place.defaults.string(forKey: "notesAccount").flatMap(TranslatorID.init)
    }

    var isRecording: Bool { current != nil }
    var isListenerReady: Bool { place.meetingListener != nil || model.isInstalled(.cohere) }
    var canRecord: Bool { store != nil && setup == .ready }
    var usesHeadphones: Bool? { sound.usesHeadphones() }
    var notesAccount: TranslationAccount? {
        guard let account = notesWriter.flatMap(model.translation.account), account.isReady, account.service is any AnsweringService else { return nil }
        return account
    }

    func meeting(_ id: Meeting.ID) -> Meeting? { all.first { $0.id == id } }

    func start() async {
        for (name, pauses) in [(NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false)] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if pauses { self?.macSleeps() } else { self?.removeOldAudio() } }
            }
        }
        await open()
        watchListener()
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                self?.removeOldAudio()
            }
        }
    }

    func open() async {
        let make = place.makeMeetingStore
        do {
            let store = try await Task.detached(priority: .utility) { try make() }.value
            let found = try await store.all()
            self.store = store
            all = found.meetings
            unreadable = found.unreadable
            problem = nil
        } catch {
            problem = switch error as? MeetingStoreError {
            case .wrongKey: .lostKey
            case .madeByNewerVersion: .madeByNewerVersion
            case nil: .cannotOpen
            }
        }
        hasLoaded = true
        await recover()
        if let sync { Task { await sync.refresh() } }
        removeOldAudio()
        writeNext()
    }

    func startOver() {
        let folder = place.meetingsFolder
        Task {
            do {
                try MeetingStore.setAside(folder)
                await open()
            } catch {
                problem = .cannotOpen
            }
        }
    }

    private func recover() async {
        for var meeting in all where meeting.stage == .recording && meeting.id != current?.id {
            guard let files = store?.files(of: meeting.id) else { return }
            meeting.length = files.length()
            meeting.wasInterrupted = true
            meeting.stage = .writing
            await keep(meeting)
        }
    }

    private func keep(_ meeting: Meeting) async {
        let text = MeetingCopy(meeting)
        var isNews = text != nil
        if let index = all.firstIndex(where: { $0.id == meeting.id }) {
            isNews = text != nil && text != MeetingCopy(all[index])
            all[index] = meeting
        } else {
            all.insert(meeting, at: 0)
        }
        if isNews { await sync?.willUpdateMeeting(meeting.id) }
        defer { if isNews, let sync { Task { await sync.changed() } } }
        do {
            try await store?.save(self.meeting(meeting.id) ?? meeting)
            if problem == .cannotSave { problem = nil }
        } catch {
            problem = .cannotSave
        }
    }

    private func change(_ id: Meeting.ID, _ edit: (inout Meeting) -> Void) async {
        guard var meeting = meeting(id) else { return }
        edit(&meeting)
        await keep(meeting)
    }
}

extension Meetings {
    func tryRecording() {
        guard setup != .trying, !isRecording else { return }
        setup = .trying
        setupProblem = nil
        Task {
            if !place.canListen(), place.canAskForMicrophone() { await place.askForMicrophone() }
            guard place.canListen() else { return finishSetup(.microphoneNotAllowed) }
            finishSetup(await hearTestSound())
        }
    }

    private func finishSetup(_ problem: SetupProblem?) {
        setupProblem = problem
        setup = problem == nil ? .ready : .needed
        place.defaults.set(problem == nil, forKey: "meetingsAreReady")
    }

    private func hearTestSound() async -> SetupProblem? {
        let ear = TestEar()
        let capture = sound.open(microphone: model.settings.microphone, Sink(sound: { ear.hear($1, on: $0) }))
        let limit = ContinuousClock.now + .seconds(80)
        while capture.opening() == .waiting || capture.opening().isFailed, ContinuousClock.now < limit { try? await Task.sleep(for: .milliseconds(100)) }
        defer { Task { await capture.stop() } }
        guard case let .open(isAllowed) = capture.opening() else { return .unanswered }
        for _ in 0..<2 {
            try? await Task.sleep(for: .milliseconds(500))
            await sound.playTestSound()
            try? await Task.sleep(for: .milliseconds(300))
            if ear.hasHeard(.others) { return ear.hasHeard(.me) ? nil : .microphoneSilent }
        }
        return isAllowed ? .othersNotHeard : .othersNotAllowed
    }
}

private extension Opening {
    var isFailed: Bool { if case .failed = self { true } else { false } }
}

private final class TestEar: @unchecked Sendable {
    private let lock = NSLock()
    private var heard: Set<Track> = []

    func hear(_ chunk: Chunk, on track: Track) {
        let isHeard = track == .me ? chunk.samples.contains { $0 != 0 } : Sound.decibels(Sound.rms(chunk.samples)) > -60
        if isHeard { lock.withLock { _ = heard.insert(track) } }
    }

    func hasHeard(_ track: Track) -> Bool { lock.withLock { heard.contains(track) } }
}

extension Meetings {
    func record(title: String = "") {
        guard setup == .ready, current == nil, !isStopping, !isQuitting else { return }
        guard let store else { return }
        guard place.canListen() else {
            problem = .cannotStart
            return
        }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var meeting = Meeting(title: title.isEmpty ? String(localized: "Meeting") : title, started: now())
        meeting.usedHeadphones = sound.usesHeadphones()
        meeting.notesAccount = notesAccount?.id.rawValue
        do {
            let folder = store.folder
            recorder = try MeetingRecorder(files: store.files(of: meeting.id), now: { [sound] in sound.now() }, freeSpace: {
                try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            })
        } catch {
            problem = .cannotStart
            return
        }
        problem = nil
        current = meeting
        live = LiveMeeting()
        (isOtherSideRefused, pausedBySleep, isDictating) = (false, false, false)
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Recording a meeting")
        openCapture()
        dictationChanged(model.session.isListening)
        Task { await keep(meeting) }
        watching = Task { [weak self] in
            while !Task.isCancelled {
                self?.look()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func openCapture() {
        guard let recorder, capture == nil else { return }
        capture = sound.open(microphone: model.settings.microphone, Sink(
            sound: { recorder.append($1, to: $0) }, event: { recorder.add($0) }, tick: { recorder.tick(isOtherAppPlaying: $0) }
        ))
    }

    private func look() {
        guard let recorder, !isStopping else { return }
        var state = recorder.state
        state.isPaused = live.isPaused
        if state != live { live = state }
        let isRefused = switch capture?.opening() {
        case .open(isAllowed: false), .unanswered: true
        default: false
        }
        if isRefused != isOtherSideRefused { isOtherSideRefused = isRefused }
        noticeUnplugging()
        if let failure = state.failure {
            problem = failure == .diskFull ? .diskFull : .cannotSave
            Task { await stop("\(failure)") }
        }
    }

    private func noticeUnplugging() {
        looks += 1
        guard looks.isMultiple(of: 20), let id = current?.id, current?.usedHeadphones == true, sound.usesHeadphones() != true else { return }
        current?.usedHeadphones = false
        Task { await change(id) { $0.usedHeadphones = false } }
    }

    func dictationChanged(_ isListening: Bool) {
        guard let recorder, isListening != isDictating else { return }
        isDictating = isListening
        recorder.dictating(isListening)
    }

    func pause(bySleep: Bool = false) {
        guard let recorder, !live.isPaused, !isStopping else { return }
        recorder.pause(bySleep ? "sleep" : nil)
        pausedBySleep = bySleep
        live.isPaused = true
        closeCapture()
    }

    func resume() {
        guard let recorder, live.isPaused, capture == nil, !isStopping else { return }
        recorder.resume()
        pausedBySleep = false
        live.isPaused = false
        Task {
            await closing?.value
            if !live.isPaused, capture == nil, !isStopping { openCapture() }
        }
    }

    private func closeCapture() {
        guard let open = capture else { return }
        capture = nil
        closing = Task { [closing] in
            await closing?.value
            await open.stop()
        }
    }

    private func macSleeps() {
        if isRecording { pause(bySleep: true) }
    }

    func stop(_ reason: String = "person") async {
        guard let recorder, var meeting = current, !isStopping else { return }
        isStopping = true
        watching?.cancel()
        closeCapture()
        await closing?.value
        closing = nil
        meeting.length = await Task.detached { recorder.finish(reason) }.value
        meeting.stage = .writing
        meeting.stoppedBecause = reason
        if let kept = self.meeting(meeting.id) { meeting.title = kept.title }
        self.recorder = nil
        current = nil
        isStopping = false
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = nil
        await keep(meeting)
        writeNext()
    }

    func finishBeforeQuitting() async {
        isQuitting = true
        while isStopping { try? await Task.sleep(for: .milliseconds(50)) }
        await stop("quit")
        writer?.cancel()
        for task in notes.values { task.cancel() }
        await writer?.value
    }
}

extension Meetings {
    private func watchListener() {
        withObservationTracking {
            _ = isListenerReady
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.writeNext()
                self?.watchListener()
            }
        }
    }

    func writeNext() {
        guard writer == nil, !isQuitting, isListenerReady, let store, let meeting = all.last(where: { $0.stage == .writing }) else { return }
        writing = (meeting.id, 0)
        writer = Task {
            if meeting.progress.attempts < rules.mostAttempts {
                await write(meeting, in: store)
            } else {
                await change(meeting.id) { $0.stage = .stuck }
            }
            writing = nil
            writer = nil
            writeNext()
        }
    }

    private func write(_ meeting: Meeting, in store: MeetingStore) async {
        guard var meeting = self.meeting(meeting.id) else { return }
        meeting.progress.attempts += 1
        await keep(meeting)
        do {
            let words = model.currentCleanup()
            let done = try await MeetingWriter(listener: place.meetingListener ?? CohereListener(helper: model.cohere.helper, rules: rules), rules: rules).write(
                meeting, from: store.files(of: meeting.id), clean: { words.clean($0) }, waitForTurn: { [weak self] in try await self?.waitForTurn() }
            ) { [weak self] meeting, part in
                await self?.keepProgress(meeting, part)
            }
            guard self.meeting(meeting.id) != nil else { return }
            await change(meeting.id) { kept in
                kept.take(from: done)
                kept.stage = .ready
                kept.readyAt = now()
            }
            if let chosen = meeting.notesAccount, chosen == notesAccount?.id.rawValue, done.hasWords { writeNotes(of: meeting.id) }
        } catch is CancellationError {
            await change(meeting.id) { $0.progress.attempts -= 1 }
        } catch {
            guard self.meeting(meeting.id) != nil else { return }
            if meeting.progress.attempts >= rules.mostAttempts || error as? EngineError == .modelMissing {
                await change(meeting.id) { $0.stage = .stuck }
            } else {
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func keepProgress(_ meeting: Meeting, _ part: Double) async {
        guard writing?.id == meeting.id else { return }
        writing?.part = part
        await change(meeting.id) { kept in
            if kept.progress.written != meeting.progress.written { kept.progress.attempts = 1 }
            kept.take(from: meeting)
        }
    }

    private func waitForTurn() async throws {
        while model.session.isBusy || (isRecording && !live.isPaused) { try await Task.sleep(for: .milliseconds(300)) }
        try Task.checkCancellation()
    }

    func writeAgain(_ id: Meeting.ID) {
        Task {
            await change(id) { meeting in
                meeting.stage = .writing
                meeting.progress.attempts = 0
            }
            writeNext()
        }
    }
}

extension Meetings {
    func writeNotes(of id: Meeting.ID) {
        guard notes[id] == nil, let account = notesAccount, let meeting = meeting(id), meeting.stage == .ready,
              let service = account.service as? any AnsweringService
        else { return }
        notesProblems[id] = nil
        writingNotes[id] = 0
        notes[id] = Task {
            do {
                let found = try await NotesWriter(longestQuestion: service.longestQuestion, language: AppLanguage.nameForNotes) { question in
                    try await account.answer(question)
                }.write(meeting, by: account.id.name, now: now()) { [weak self] part in
                    await self?.notesAdvanced(id, part)
                }
                try Task.checkCancellation()
                await change(id) { $0.notes = found }
            } catch is CancellationError {
            } catch {
                notesProblems[id] = error as? TranslationProblem ?? .failed
            }
            writingNotes[id] = nil
            notes[id] = nil
        }
    }

    private func notesAdvanced(_ id: Meeting.ID, _ part: Double) {
        if writingNotes[id] != nil { writingNotes[id] = part }
    }

    func acceptOwner(of point: Int, in id: Meeting.ID) {
        Task {
            await change(id) { meeting in
                guard let index = meeting.notes?.points.firstIndex(where: { $0.id == point }) else { return }
                meeting.notes?.points[index].isOwnerAccepted = true
            }
        }
    }

    func rename(_ id: Meeting.ID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, meeting(id)?.title != title else { return }
        Task { await change(id) { $0.title = title } }
    }

    func delete(_ id: Meeting.ID) {
        guard id != current?.id else { return }
        takeAway(id)
        Task {
            await sync?.willDeleteMeeting(id)
            defer { if let sync { Task { await sync.changed() } } }
            do { try await store?.delete(id) } catch {
                problem = .cannotSave
                await open()
            }
        }
    }

    private func takeAway(_ id: Meeting.ID) {
        notes[id]?.cancel()
        if writing?.id == id { writer?.cancel() }
        all.removeAll { $0.id == id }
    }

    func deleteAudio(of id: Meeting.ID) {
        guard let meeting = meeting(id), meeting.stage == .ready || meeting.stage == .stuck, meeting.isAudioKept else { return }
        Task {
            do {
                try await store?.deleteAudio(of: id)
                await change(id) { $0.isAudioKept = false }
            } catch {
                problem = .cannotSave
            }
        }
    }

    func removeOldAudio() {
        for meeting in all where meeting.stage == .ready && meeting.isAudioKept {
            guard let end = audioEnds(for: meeting), end <= now() else { continue }
            deleteAudio(of: meeting.id)
        }
    }

    func audioEnds(for meeting: Meeting) -> Date? {
        meeting.readyAt.flatMap { Calendar.current.date(byAdding: .day, value: rules.audioDays, to: $0) }
    }

    var audioDays: Int { rules.audioDays }

    func sound(of line: Meeting.Line, in id: Meeting.ID) -> MeetingSound? {
        guard let store, meeting(id)?.isAudioKept == true else { return nil }
        return store.files(of: id).read(line.track)
    }
}

private extension Meeting {
    mutating func take(from written: Meeting) {
        lines = written.lines
        marks = written.marks
        length = written.length
        progress.written = written.progress.written
        progress.finished = written.progress.finished
    }
}

extension AppLanguage {
    static var nameForNotes: String {
        code == "ar" ? "Egyptian Arabic, in Arabic letters, with English terms kept in English" : Locale(identifier: "en").localizedString(forIdentifier: code) ?? "English"
    }
}

extension Meetings: SharedMeetings {
    func stamps() async throws -> [UUID: MeetingStamp] {
        guard store != nil else { throw MeetingsNotOpen() }
        let (meetings, before) = (all, stamped)
        let after = await Task.detached(priority: .utility) {
            meetings.reduce(into: [UUID: (meeting: Meeting, stamp: MeetingStamp)]()) { found, meeting in
                if let old = before[meeting.id], old.meeting == meeting { return found[meeting.id] = old }
                found[meeting.id] = (meeting, MeetingStamp(started: meeting.started, print: MeetingCopy(meeting)?.data.map(MeetingStamp.print)))
            }
        }.value
        stamped = after
        return after.mapValues(\.stamp)
    }

    func text(of id: UUID) async -> Data? { meeting(id).flatMap(MeetingCopy.init)?.data }

    func keep(_ text: Data, as id: UUID) async throws -> MeetingKept {
        guard let store else { throw MeetingsNotOpen() }
        guard let copy = MeetingCopy(text), copy.id == id else { return .unreadable }
        let mine = meeting(id)
        if let mine, mine.stage != .ready { return .busy }
        let merged = copy.meeting(over: mine, hasAudio: mine == nil && store.hasAudio(of: id))
        guard let print = MeetingCopy(merged)?.data.map(MeetingStamp.print) else { return .unreadable }
        try await store.save(merged)
        if let now = meeting(id) {
            guard now == mine else {
                try await store.save(now)
                return .busy
            }
            all.removeAll { $0.id == id }
        } else if mine != nil {
            return .busy
        }
        all.insert(merged, at: all.firstIndex { $0.started < merged.started } ?? all.endIndex)
        if mine == nil, unreadable > 0 { unreadable = try await store.all().unreadable }
        return .kept(print: print)
    }

    func drop(_ ids: Set<UUID>) async throws {
        guard let store else { throw MeetingsNotOpen() }
        for id in ids {
            takeAway(id)
            try await store.delete(id)
        }
    }
}

private struct MeetingsNotOpen: Error {}

extension Meetings: MeetingKeeper {}
