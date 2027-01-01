import AppKit
import CaptureKit
import Observation

@MainActor @Observable
final class CheckModel {
    enum Phase: Equatable { case idle, preparing, recording, finishing }

    struct Reading: Equatable {
        var index = 0
        var take: Int
        var start: Double
        var done: Bool { index >= Words.sentences.count }
    }

    private(set) var phase = Phase.idle
    private(set) var live = Live()
    private(set) var reading: Reading?
    private(set) var completed = 0
    private(set) var numbers = Numbers()
    private(set) var message: String?
    private(set) var problem: String?
    private(set) var needsRestart = false
    private(set) var stored = Deleted(files: 0, bytes: 0)
    private(set) var mode = Mode.quiet
    private(set) var app: CallApp?
    private(set) var route: Route?
    private(set) var judgesWords: Bool?
    private var detected: Route?
    private var forced: Bool?

    private let backend: any Backend
    private let store: Store
    private let home: URL
    private let listener: @Sendable () async -> (any Listening)?
    private var recorder: Recorder?
    private var capture: (any Capturing)?
    private var ticker: Task<Void, Never>?
    private var awake: NSObjectProtocol?

    init(backend: any Backend, home: URL, listener: @escaping @Sendable () async -> (any Listening)?) {
        self.backend = backend
        self.home = home
        self.listener = listener
        store = Store(root: home.appending(path: "Recordings"))
        if let data = try? Data(contentsOf: numbersFile), let saved = try? JSONDecoder().decode(Numbers.self, from: data) { numbers = saved }
        stored = store.contents()
    }

    var report: Report { Report(numbers) }
    var ready: Bool { numbers.preparations.last?.heard == true && numbers.preparations.last?.microphone == true }
    var busy: Bool { phase != .idle }
    var unfinished: [Session] {
        let known = Set(numbers.results.filter { $0.takes.allSatisfy { $0.hits != nil } || judgesWords == false }.map(\.id))
        return store.sessions().filter { !known.contains($0.id) }
    }
    var reportFile: URL { home.appending(path: "report.md") }
    private var numbersFile: URL { home.appending(path: "numbers.json") }

    func prepare() async {
        guard phase == .idle, !needsRestart else { return }
        phase = .preparing
        problem = nil
        message = "لو macOS سألك، رد على السؤال دلوقتي."
        let allowed = await backend.askMicrophone()
        judgesWords = await listener() != nil
        var result = Preparation(microphone: allowed, heard: false)
        if allowed {
            for _ in 0..<2 where !result.heard && !needsRestart { await trySound(&result) }
        }
        phase = .idle
        message = nil
        if needsRestart {
            problem = "سؤال macOS فضل من غير رد حوالي دقيقة. اقفل البرنامج وافتحه تاني، وجرّب من الأول."
            return
        }
        numbers.preparations.append(result)
        save()
        if !allowed {
            problem = "الميكروفون مقفول. افتحه من إعدادات الماك وجرّب تاني."
        } else if !result.microphone {
            problem = "الإذن موجود بس مفيش صوت جاي من الميكروفون. بص على الميكروفون المختار في إعدادات الصوت."
        } else if !result.heard {
            problem = result.probe == false
                ? "إذن صوت الماك مقفول. افتحه من إعدادات الماك وجرّب تاني."
                : "الصوت التجريبي ماتسمعش. غالباً إذن صوت الماك مقفول."
        } else {
            message = "تمام، الميكروفون وصوت الماك الاتنين مسموعين."
        }
    }

    private func trySound(_ result: inout Preparation) async {
        let ear = Ear()
        let capture = backend.open(Sink(sound: { ear.hear($0, $1) }, event: { _ in }))
        var opened = false
        let limit = backend.now() + 80
        wait: while backend.now() < limit {
            switch capture.opening() {
            case .open(let probe, let answered):
                result.probe = probe
                if answered > 1 { result.answered = answered }
                opened = true
                break wait
            case .unanswered:
                break wait
            case .waiting, .failed:
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        if case .waiting = capture.opening() { needsRestart = true }
        if case .unanswered = capture.opening() { needsRestart = true }
        if opened {
            let began = backend.now()
            try? await Task.sleep(for: .milliseconds(500))
            ear.reset()
            let sound = FileManager.default.temporaryDirectory.appending(path: "capture-check-\(UUID().uuidString).wav")
            if (try? Self.writeTestSound(sound)) != nil { await backend.playTestSound(sound) }
            try? FileManager.default.removeItem(at: sound)
            try? await Task.sleep(for: .milliseconds(300))
            result.heard = ear.heard(.others, above: -60)
            result.microphone = ear.heard(.me, above: Audio.silence)
            result.noticed = result.heard ? nil : backend.now() - began
        }
        await capture.stop()
    }

    private static func writeTestSound(_ url: URL) throws {
        let writer = try WaveWriter(url: url)
        try writer.write((0..<Int(Audio.rate * 1.2)).map { index in
            let time = Double(index) / Audio.rate
            return Float(0.15 * sin(2 * .pi * (time < 0.6 ? 523 : 659) * time) * min(1, min(time, 1.2 - time) * 50))
        })
        try writer.close()
    }

    func start(_ mode: Mode, app: CallApp? = nil) {
        guard phase == .idle, ready, !needsRestart else { return }
        problem = nil
        message = nil
        let free = try? FileManager.default.homeDirectoryForCurrentUser
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        if let free, free < 2_000_000_000 {
            problem = "المساحة الفاضية أقل من 2 جيجا."
            return
        }
        do {
            let backend = backend
            let recorder = try Recorder(session: store.create(SessionInfo(mode: mode, app: app)), now: { backend.now() })
            self.recorder = recorder
            capture = backend.open(Sink(sound: { recorder.append($1, to: $0) }, event: { recorder.add($0) }))
        } catch {
            problem = "ماقدرش أبدأ التسجيل: \(error.localizedDescription)"
            return
        }
        self.mode = mode
        self.app = app
        live = Live()
        route = nil
        detected = nil
        forced = nil
        reading = nil
        completed = 0
        phase = .recording
        NSApp?.dockTile.badgeLabel = "REC"
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "Recording")
        ticker = Task { [weak self] in await self?.follow() }
    }

    private func follow() async {
        let backend = backend
        while !Task.isCancelled, let recorder {
            let (activity, route) = await Task.detached(priority: .utility) { (backend.activity(), backend.route()) }.value
            guard !Task.isCancelled else { return }
            if route != detected {
                detected = route
                forced = nil
            }
            show()
            recorder.tick(activity: activity, route: self.route)
            for _ in 0..<5 {
                live = recorder.state
                if live.failure != nil {
                    Task { await stop("write-failed") }
                    return
                }
                if capture?.opening() == .unanswered { needsRestart = true }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func switchHeadphones() {
        forced = !(route?.headphones ?? false)
        show()
    }

    private func show() {
        route = forced.map { Route(headphones: $0, kind: detected?.kind ?? "") } ?? detected
    }

    func beginReading() {
        guard phase == .recording, reading == nil, let recorder else { return }
        reading = Reading(take: completed, start: recorder.elapsed)
    }

    func nextSentence() {
        guard let recorder, var now = reading, !now.done else { return }
        let end = recorder.elapsed
        var event = Event(.sentence, at: end)
        event.sentence = now.index
        event.take = now.take
        event.gap = Gap(start: now.start, length: end - now.start)
        recorder.add(event)
        now.index += 1
        now.start = end
        reading = now
        if now.done {
            completed += 1
            reading = nil
        }
    }

    func repeatSentence() {
        guard let recorder else { return }
        reading?.start = recorder.elapsed
    }

    func stop(_ reason: String = "stop") async {
        guard phase == .recording, let recorder else { return }
        phase = .finishing
        reading = nil
        ticker?.cancel()
        let failure = recorder.state.failure
        await capture?.stop()
        let ended = await Task.detached { Swift.Result { try recorder.finish(reason) } }.value
        capture = nil
        self.recorder = nil
        NSApp?.dockTile.badgeLabel = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        await study([recorder.session])
        if let failure { problem = "التسجيل وقف: \(failure)" }
        if case .failure(let error) = ended { problem = "التسجيل ماتقفلش صح: \(error.localizedDescription)" }
        if reason == "sleep" { problem = "الماك نام، فالتسجيل وقف واتحفظ." }
    }

    func finishUnfinished() async {
        guard phase == .idle else { return }
        phase = .finishing
        await study(unfinished)
    }

    private func study(_ sessions: [Session]) async {
        message = "بحسب الأرقام..."
        let listener = listener
        for session in sessions {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try await Analysis(session).run(listener: await listener())
                }.value
                if let old = numbers.results.firstIndex(where: { $0.id == result.id }) {
                    numbers.results[old] = result
                } else {
                    numbers.results.append(result)
                }
            } catch {
                problem = "ماقدرش أحسب الأرقام: \(error.localizedDescription)"
            }
        }
        save()
        stored = store.contents()
        message = nil
        phase = .idle
    }

    func deleteEverything() {
        guard phase == .idle else { return }
        do {
            let gone = try store.deleteEverything()
            stored = store.contents()
            guard stored.files == 0, !FileManager.default.fileExists(atPath: store.root.path) else {
                throw StoreError.stillThere(stored.files)
            }
            problem = nil
            message = "اتمسح \(gone.files) ملف، واتأكدت إن الفولدر مش موجود. الباقي 0."
        } catch {
            message = nil
            problem = "المسح ماكملش: \(error). الفولدر: \(store.root.path)"
        }
    }

    func forgetNumbers() {
        guard phase == .idle else { return }
        numbers = Numbers()
        try? FileManager.default.removeItem(at: numbersFile)
        try? FileManager.default.removeItem(at: reportFile)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(numbers).write(to: numbersFile, options: .atomic)
            try report.markdown.write(to: reportFile, atomically: true, encoding: .utf8)
        } catch {
            problem = "التقرير ماتحفظش: \(error.localizedDescription)"
        }
    }
}

private final class Ear: @unchecked Sendable {
    private let lock = NSLock()
    private var levels: [Track: Float] = [:]

    func hear(_ track: Track, _ chunk: Chunk) {
        let level = Audio.decibels(Audio.rms(chunk.samples))
        lock.withLock { levels[track] = max(levels[track] ?? Audio.silence, level) }
    }

    func reset() { lock.withLock { levels = [:] } }
    func heard(_ track: Track, above level: Float) -> Bool { lock.withLock { (levels[track] ?? Audio.silence) > level } }
}
