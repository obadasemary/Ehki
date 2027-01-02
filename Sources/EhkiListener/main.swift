import CTranscribe
import EhkiTranscriber
import Foundation

private struct Request {
    let kind: UInt8
    let samples: [Float]
}

private enum Kind {
    static let voice: UInt8 = 1
    static let automatic: UInt8 = 2
    static let arabic: UInt8 = 3
    static let english: UInt8 = 4
    static let prepare: UInt8 = 5
}

private final class Inbox: @unchecked Sendable {
    private let lock = NSLock()
    private let arrived = DispatchSemaphore(value: 0)
    private var requests: [Request] = []

    func add(_ request: Request) {
        lock.withLock { requests.append(request) }
        arrived.signal()
    }

    func next() -> Request {
        arrived.wait()
        return lock.withLock { requests.removeFirst() }
    }
}

private func readExactly(_ count: Int) -> [UInt8]? {
    var bytes = [UInt8](repeating: 0, count: count)
    var have = 0
    while have < count {
        let got = bytes.withUnsafeMutableBytes { read(STDIN_FILENO, $0.baseAddress! + have, count - have) }
        if got < 0, errno == EINTR { continue }
        guard got > 0 else { return nil }
        have += got
    }
    return bytes
}

private func answer(_ output: Int32, status: Int32, _ bytes: UnsafeRawBufferPointer) {
    var message = [UInt8]()
    message.reserveCapacity(8 + bytes.count)
    withUnsafeBytes(of: UInt32(bitPattern: status).littleEndian) { message.append(contentsOf: $0) }
    withUnsafeBytes(of: UInt32(bytes.count).littleEndian) { message.append(contentsOf: $0) }
    message.append(contentsOf: bytes)
    var sent = 0
    while sent < message.count {
        let wrote = message.withUnsafeBytes { write(output, $0.baseAddress! + sent, message.count - sent) }
        if wrote < 0, errno == EINTR { continue }
        guard wrote > 0 else { _exit(1) }
        sent += wrote
    }
}

private final class VoiceModel {
    private let session: OpaquePointer

    init?(path: String) {
        var model: OpaquePointer?
        var session: OpaquePointer?
        guard transcribe_model_load_file(path, nil, &model) == TRANSCRIBE_OK,
              transcribe_vad_session_init(model, nil, &session) == TRANSCRIBE_OK, let session
        else { return nil }
        self.session = session
    }

    func answer(_ samples: [Float], to output: Int32) {
        let status = samples.isEmpty
            ? transcribe_vad_stream_flush(session)
            : transcribe_vad_stream_feed(session, samples, Int32(samples.count))
        var result = transcribe_vad_result()
        transcribe_vad_result_init(&result)
        transcribe_vad_get_result(session, &result)
        let count = status == TRANSCRIBE_OK ? Int(result.n_probs) : 0
        let found = UnsafeRawBufferPointer(start: transcribe_vad_probs(session), count: count * 4)
        EhkiListener.answer(output, status: Int32(status.rawValue), found)
    }
}

private func answer(_ request: Request, with speech: SpeechModel, to output: Int32) {
    let language: String? = switch request.kind {
    case Kind.arabic: "ar"
    case Kind.english: "en"
    default: nil
    }
    let heard = speech.run(request.samples, language)
    Array(heard.text.utf8).withUnsafeBytes { answer(output, status: heard.status, $0) }
}

private let loadFailed: Int32 = 1000

guard CommandLine.arguments.count == 3 else { exit(2) }
private let output = dup(STDOUT_FILENO)
private let nowhere = open("/dev/null", O_WRONLY)
dup2(nowhere, STDOUT_FILENO)
dup2(nowhere, STDERR_FILENO)
signal(SIGPIPE, SIG_IGN)
transcribe_log_set({ _, _, _ in }, nil)

private let inbox = Inbox()
private let reader = Thread {
    while let header = readExactly(5) {
        let count = header[1...].reversed().reduce(0) { $0 << 8 | Int($1) }
        guard count <= 16_000 * 60, let bytes = count == 0 ? [] : readExactly(count * 4) else { break }
        let samples = bytes.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        inbox.add(Request(kind: header[0], samples: samples))
    }
    _exit(0)
}
reader.start()

private var voice: VoiceModel?
private var speech: SpeechModel?
private let nothing = UnsafeRawBufferPointer(start: nil, count: 0)
while true {
    autoreleasepool {
        let request = inbox.next()
        if request.kind == Kind.voice {
            voice = voice ?? VoiceModel(path: CommandLine.arguments[1])
            guard let voice else { return answer(output, status: loadFailed, nothing) }
            voice.answer(request.samples, to: output)
        } else {
            let isNew = speech == nil
            speech = speech ?? SpeechModel(path: CommandLine.arguments[2])
            guard let speech else { return answer(output, status: loadFailed, nothing) }
            guard request.kind == Kind.prepare else { return answer(request, with: speech, to: output) }
            if isNew { speech.warmUp() }
            answer(output, status: 0, nothing)
        }
    }
}
