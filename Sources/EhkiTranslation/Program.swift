#if os(macOS)
import EhkiCore
import Foundation
import Synchronization

public struct ProgramCall: Sendable {
    public let program: URL
    public let arguments: [String]
    public var input = Data()
    public var folder: URL
    public var environment: [String: String] = [:]
    public var hidden: Set<String> = []
    public var limit = Duration.seconds(30)
}

public struct ProgramAnswer: Sendable {
    public let status: Int32
    public let output: Data
    public let errors: Data

    public init(status: Int32 = 0, output: Data = Data(), errors: Data = Data()) {
        self.status = status
        self.output = output
        self.errors = errors
    }
}

public protocol ProgramRunner: Sendable {
    func find(_ name: String) -> URL?
    func run(_ call: ProgramCall, heard: @escaping @Sendable (Data) -> Void) async throws -> ProgramAnswer
}

public struct NoPrograms: ProgramRunner {
    public init() {}
    public func find(_: String) -> URL? { nil }
    public func run(_: ProgramCall, heard _: @escaping @Sendable (Data) -> Void) async throws -> ProgramAnswer { throw TranslationProblem.failed }
}

public struct InstalledPrograms: ProgramRunner {
    private static let longestOutput = 4_194_304
    private let folders: [URL]
    private let grace: Duration

    public init(folders: [URL]? = nil, grace: Duration = .seconds(2)) {
        let home = URL.homeDirectory
        self.folders = folders ?? [
            home.appending(path: ".local/bin"), URL(filePath: "/opt/homebrew/bin"), URL(filePath: "/usr/local/bin"), home.appending(path: "bin"),
            home.appending(path: ".claude/local"),
        ]
        self.grace = grace
    }

    public func find(_ name: String) -> URL? {
        folders.map { $0.appending(path: name) }.first { file in
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder) && !isFolder.boolValue
                && FileManager.default.isExecutableFile(atPath: file.path)
        }
    }

    public func run(_ call: ProgramCall, heard: @escaping @Sendable (Data) -> Void) async throws -> ProgramAnswer {
        try Task.checkCancellation()
        let (input, output, errors) = (Pipe(), Pipe(), Pipe())
        let (kept, complaints) = (Gathered(), Gathered())
        let running = Running(grace: grace)
        let process = Process()
        process.executableURL = call.program
        process.arguments = call.arguments
        process.currentDirectoryURL = call.folder
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        process.environment = Self.environment(for: call)
        let (endings, ending) = AsyncStream.makeStream(of: Int32.self)
        process.terminationHandler = { process in
            running.ended()
            ending.yield(process.terminationStatus)
            ending.finish()
        }
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        output.fileHandleForReading.readabilityHandler = { handle in
            let piece = handle.availableData
            if piece.isEmpty { handle.readabilityHandler = nil }
            kept.take(piece, atMost: Self.longestOutput)
            if !piece.isEmpty { heard(piece) }
        }
        errors.fileHandleForReading.readabilityHandler = { handle in
            let piece = handle.availableData
            if piece.isEmpty { handle.readabilityHandler = nil }
            complaints.take(piece, atMost: 65_536)
        }
        defer {
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
        }
        do {
            try process.run()
        } catch {
            throw TranslationProblem.failed
        }
        running.started(process.processIdentifier)
        DispatchQueue.global().async {
            try? input.fileHandleForWriting.write(contentsOf: call.input)
            try? input.fileHandleForWriting.close()
        }
        let waiting = Task {
            try await Task.sleep(for: call.limit)
            running.stop(becauseLate: true)
        }
        defer { waiting.cancel() }
        let status = await withTaskCancellationHandler {
            await Task.detached {
                for await status in endings { return status }
                return -1
            }.value
        } onCancel: {
            running.stop(becauseLate: false)
        }
        for _ in 0..<50 where !(kept.isOver && complaints.isOver) { await Self.pause() }
        try Task.checkCancellation()
        if running.wasLate { throw TranslationProblem.tooSlow }
        return ProgramAnswer(status: status, output: kept.data, errors: complaints.data)
    }

    private static func pause() async {
        await Task.detached { try? await Task.sleep(for: .milliseconds(10)) }.value
    }

    private static func environment(for call: ProgramCall) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let folder = call.program.deletingLastPathComponent().path
        environment["PATH"] = [folder, environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        environment["PWD"] = call.folder.path
        return environment.filter { !call.hidden.contains($0.key) }.merging(call.environment) { $1 }
    }
}

private final class Gathered: Sendable {
    private let state = Mutex((data: Data(), isOver: false))

    var data: Data { state.withLock { $0.data } }
    var isOver: Bool { state.withLock { $0.isOver } }

    func take(_ piece: Data, atMost limit: Int) {
        state.withLock { state in
            if piece.isEmpty { state.isOver = true }
            state.data.append(piece.prefix(max(0, limit - state.data.count)))
        }
    }
}

private final class Running: Sendable {
    private struct State {
        var process: pid_t?
        var isOver = false
        var isStopping = false
        var wasLate = false
    }

    private let state = Mutex(State())
    private let grace: Duration

    init(grace: Duration) { self.grace = grace }

    var wasLate: Bool { state.withLock { $0.wasLate } }

    func started(_ process: pid_t) {
        let isStopping = state.withLock { state in
            state.process = process
            return state.isStopping
        }
        if isStopping { signal() }
    }

    func ended() { state.withLock { $0.isOver = true } }

    func stop(becauseLate: Bool) {
        let isFirst = state.withLock { state in
            guard !state.isOver, !state.isStopping else { return false }
            state.isStopping = true
            state.wasLate = becauseLate
            return true
        }
        if isFirst { signal() }
    }

    private func signal() {
        send(SIGTERM)
        Task.detached { [self] in
            try? await Task.sleep(for: grace)
            send(SIGKILL)
        }
    }

    private func send(_ signal: Int32) {
        state.withLock { state in
            guard let process = state.process, !state.isOver else { return }
            kill(getpgid(process) == process ? -process : process, signal)
        }
    }
}
#endif
