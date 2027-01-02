#if os(macOS)
import Dispatch
import EhkiCore
import Foundation

public actor ListenerHelper {
    public struct Heard: Equatable, Sendable {
        public let text: String
        public let isComplete: Bool
    }

    private final class Running: @unchecked Sendable {
        let process = Process()
        let input = Pipe()
        let output = Pipe()

        init(executable: URL, arguments: [String]) throws {
            process.executableURL = executable
            process.arguments = arguments
            process.environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { throw EngineError.serverStopped }
            try process.run()
        }

        func end() {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }

        func ask(_ kind: UInt8, _ samples: [Float]) throws -> (status: UInt32, bytes: Data) {
            var message = Data([kind])
            withUnsafeBytes(of: UInt32(samples.count).littleEndian) { message.append(contentsOf: $0) }
            samples.withUnsafeBytes { message.append(contentsOf: $0) }
            try input.fileHandleForWriting.write(contentsOf: message)
            let header = try read(8)
            let fields = header.withUnsafeBytes { ($0.loadUnaligned(as: UInt32.self), $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) }
            return (UInt32(littleEndian: fields.0), try read(Int(UInt32(littleEndian: fields.1))))
        }

        private func read(_ count: Int) throws -> Data {
            var data = Data()
            while data.count < count {
                guard let more = try output.fileHandleForReading.read(upToCount: count - data.count), !more.isEmpty else {
                    throw EngineError.serverStopped
                }
                data.append(more)
            }
            return data
        }
    }

    private enum Status {
        static let fine: UInt32 = 0
        static let cutShort: Set<UInt32> = [18, 19]
        static let loadFailed: UInt32 = 1000
    }

    private let queue = DispatchSerialQueue(label: "ehki.listener", qos: .userInitiated)
    private let executable: URL
    private let models: [URL]
    private let idleLimit: Duration
    private let answerLimit: Duration
    private var running: Running?
    private var idle: Task<Void, Never>?
    private var uses = 0
    private var isKept = false
    private var isOutdated = false

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init(
        executable: URL, voiceModel: URL, speechModel: URL,
        idleLimit: Duration = .seconds(60), answerLimit: Duration = .seconds(120)
    ) {
        self.executable = executable
        models = [voiceModel, speechModel]
        self.idleLimit = idleLimit
        self.answerLimit = answerLimit
    }

    deinit { running?.end() }

    public var isRunning: Bool { running?.process.isRunning == true }
    var processIdentifier: Int32? { running?.process.processIdentifier }

    public func prepare() async throws {
        guard try await ask(5, []).status == Status.fine else { throw EngineError.badAnswer }
    }

    public func keepLoaded(_ keeps: Bool) {
        guard isKept != keeps else { return }
        isKept = keeps
        scheduleStop()
    }

    public func voice(in samples: [Float]) async throws -> [Float] {
        let answer = try await ask(1, samples)
        guard answer.status == Status.fine else { throw EngineError.badAnswer }
        return [Float](unsafeUninitializedCapacity: answer.bytes.count / 4) { buffer, count in
            count = answer.bytes.copyBytes(to: buffer) / 4
        }
    }

    public func hear(_ samples: [Float], language: SpokenLanguage) async throws -> Heard {
        let kind: UInt8 = switch language {
        case .automatic: 2
        case .arabic: 3
        case .english: 4
        }
        let answer = try await ask(kind, samples)
        guard answer.status == Status.fine || Status.cutShort.contains(answer.status) else { throw EngineError.badAnswer }
        return Heard(text: String(decoding: answer.bytes, as: UTF8.self), isComplete: answer.status == Status.fine)
    }

    public func keepRunning<Result: Sendable>(_ work: @Sendable () async throws -> Result) async rethrows -> Result {
        uses += 1
        idle?.cancel()
        defer {
            uses -= 1
            scheduleStop()
        }
        return try await work()
    }

    public func modelChanged() {
        if uses == 0 { stop() } else { isOutdated = true }
    }

    public func stop() {
        isOutdated = false
        idle?.cancel()
        running?.end()
        running = nil
    }

    private func ask(_ kind: UInt8, _ samples: [Float]) async throws -> (status: UInt32, bytes: Data) {
        try Task.checkCancellation()
        for model in models where !FileManager.default.fileExists(atPath: model.path) { throw EngineError.modelMissing }
        idle?.cancel()
        defer { scheduleStop() }
        if !isRunning { running = try start() }
        guard let running else { throw EngineError.serverStopped }
        let limit = DispatchWorkItem { running.end() }
        DispatchQueue.global().asyncAfter(deadline: .now() + .milliseconds(Int(answerLimit / .milliseconds(1))), execute: limit)
        defer { limit.cancel() }
        do {
            let answer = try await withTaskCancellationHandler { try running.ask(kind, samples.map(Self.safe)) } onCancel: { running.end() }
            guard answer.status != Status.loadFailed else { throw EngineError.cannotLoad(models[kind == 1 ? 0 : 1].lastPathComponent) }
            return answer
        } catch {
            running.end()
            self.running = nil
            try Task.checkCancellation()
            throw error is EngineError ? error : EngineError.serverStopped
        }
    }

    private func start() throws -> Running {
        do {
            return try Running(executable: executable, arguments: models.map(\.path))
        } catch {
            throw EngineError.serverStopped
        }
    }

    private func scheduleStop() {
        idle?.cancel()
        if uses == 0, isOutdated { return stop() }
        guard uses == 0, !isKept, running != nil else { return }
        idle = Task { [idleLimit, weak self] in
            try? await Task.sleep(for: idleLimit)
            guard !Task.isCancelled else { return }
            await self?.stopIfIdle()
        }
    }

    private func stopIfIdle() {
        if uses == 0 { stop() }
    }

    private static func safe(_ sample: Float) -> Float {
        sample.isFinite ? max(-1, min(1, sample)) : 0
    }
}
#endif
