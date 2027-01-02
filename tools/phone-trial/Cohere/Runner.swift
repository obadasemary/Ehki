import CTranscribe
import Foundation

final class Log {
    static var shared = Log(nil)
    private let handle: Int32
    private let born = ContinuousClock.now
    private let lock = NSLock()
    var heard: ((String) -> Void)?

    init(_ path: String?) {
        handle = path.map { open($0, O_WRONLY | O_CREAT | O_APPEND, 0o644) } ?? STDOUT_FILENO
    }

    func add(_ event: String, _ fields: [String: Any] = [:]) {
        var line = fields
        line["event"] = event
        line["t"] = ((ContinuousClock.now - born).seconds * 1000).rounded() / 1000
        line["used"] = Memory.read().used.rounded()
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
        lock.lock()
        (data + Data([10])).withUnsafeBytes { _ = write(handle, $0.baseAddress, $0.count) }
        fsync(handle)
        lock.unlock()
        heard?("\(event) \(fields["clip"] ?? "") \(fields["seconds"] ?? "")")
    }
}

extension Duration {
    var seconds: Double { Double(components.seconds) + Double(components.attoseconds) / 1e18 }
}

func timed<T>(_ work: () -> T) -> (T, Double) {
    let start = ContinuousClock.now
    let value = work()
    return (value, (((ContinuousClock.now - start).seconds) * 1000).rounded() / 1000)
}

func processorSeconds() -> Double {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
}

func samples(_ url: URL) -> [Float] {
    guard let data = try? Data(contentsOf: url), let mark = data.range(of: Data("data".utf8)) else { return [] }
    return data[(mark.upperBound + 4)...].withUnsafeBytes { raw in
        (0..<raw.count / 2).map { Float(raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self)) / 32768 }
    }
}

final class Engine {
    let kind: String
    private var model: OpaquePointer?
    private var session: OpaquePointer?
    private static var deadline = ContinuousClock.now

    static func watchMessages() {
        transcribe_log_set({ level, message, _ in
            guard let message, level == TRANSCRIBE_LOG_LEVEL_WARN || level == TRANSCRIBE_LOG_LEVEL_ERROR else { return }
            Log.shared.add("engine", ["message": String(cString: message).trimmingCharacters(in: .whitespacesAndNewlines)])
        }, nil)
    }

    init?(_ path: String, _ backend: transcribe_backend_request, _ kind: String, threads: Int32 = 0) {
        self.kind = kind
        Log.shared.add("loading", ["kind": kind])
        var settings = transcribe_model_load_params()
        transcribe_model_load_params_init(&settings)
        settings.backend = backend
        let (status, seconds) = timed { transcribe_model_load_file(path, &settings, &model) }
        guard status == TRANSCRIBE_OK, let model else {
            Log.shared.add("load failed", ["kind": kind, "status": Int(status.rawValue), "seconds": seconds])
            return nil
        }
        guard open(threads) else { return nil }
        let (_, warm) = timed { run([Float](repeating: 0, count: 16000), "ar") }
        let memory = Memory.read()
        Log.shared.add("loaded", ["kind": kind, "seconds": seconds, "warm": warm, "backend": String(cString: transcribe_model_backend(model)), "free": memory.free.rounded(), "limit": (memory.used + memory.free).rounded(), "peak": memory.peak.rounded()])
    }

    func open(_ threads: Int32) -> Bool {
        if let session { transcribe_session_free(session) }
        session = nil
        var settings = transcribe_session_params()
        transcribe_session_params_init(&settings)
        settings.n_threads = threads
        let status = transcribe_session_init(model, &settings, &session)
        guard status == TRANSCRIBE_OK, let session else {
            Log.shared.add("session failed", ["kind": kind, "status": Int(status.rawValue)])
            return false
        }
        transcribe_set_abort_callback(session, { _ in ContinuousClock.now > Engine.deadline }, nil)
        return true
    }

    deinit {
        if let session { transcribe_session_free(session) }
        if let model { transcribe_model_free(model) }
    }

    func run(_ sound: [Float], _ language: String?) -> (good: Bool, status: Int, text: String) {
        var settings = transcribe_run_params()
        transcribe_run_params_init(&settings)
        settings.timestamps = TRANSCRIBE_TIMESTAMPS_NONE
        Engine.deadline = ContinuousClock.now + .seconds(150)
        let hint = language.map { strdup($0) } ?? nil
        defer { free(hint) }
        settings.language = UnsafePointer(hint)
        let status = transcribe_run(session, sound, Int32(sound.count), &settings)
        let good = [TRANSCRIBE_OK, TRANSCRIBE_ERR_OUTPUT_TRUNCATED, TRANSCRIBE_ERR_OUTPUT_REPETITION].contains(status)
        let text = good ? transcribe_full_text(session).map { String(cString: $0) } ?? "" : ""
        return (good, Int(status.rawValue), text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @discardableResult
    func hear(_ clip: String, _ sound: [Float], _ place: String, twice: Bool = true, _ extra: [String: Any] = [:]) -> Bool {
        Log.shared.add("hearing", ["clip": clip, "kind": kind, "place": place])
        let used = processorSeconds()
        let (free, first) = twice ? timed { run(sound, nil) } : ((good: true, status: 0, text: ""), 0)
        let (arabic, second) = timed { run(sound, "ar") }
        let memory = Memory.read()
        var line: [String: Any] = [
            "clip": clip, "kind": kind, "place": place, "first": first, "second": second,
            "seconds": ((first + second) * 1000).rounded() / 1000, "processor": ((processorSeconds() - used) * 10).rounded() / 10,
            "status": free.status, "statusArabic": arabic.status, "free": memory.free.rounded(), "peak": memory.peak.rounded(),
            "heat": ProcessInfo.processInfo.thermalState.rawValue, "text": free.text, "arabic": arabic.text,
        ]
        line.merge(extra) { $1 }
        Log.shared.add("heard", line)
        return free.good && arabic.good
    }
}
