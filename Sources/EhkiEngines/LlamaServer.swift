#if os(macOS)
import Foundation

public actor LlamaServer {
    public struct Connection: Sendable {
        public let url: URL
        public let key: String
    }

    private let executable: URL
    private let arguments: [String]
    private let idleLimit: Duration
    private var process: Process?
    private var lifeline: Pipe?
    private var starting: Task<Connection, Error>?
    private var idle: Task<Void, Never>?
    private var uses = 0
    private var isKept = false
    private var isOutdated = false

    public init(executable: URL, arguments: [String], idleLimit: Duration = .seconds(15 * 60)) {
        self.executable = executable
        self.arguments = arguments
        self.idleLimit = idleLimit
    }

    public var isRunning: Bool { process?.isRunning == true }

    public func use<Result: Sendable>(_ work: @Sendable (Connection) async throws -> Result) async throws -> Result {
        uses += 1
        idle?.cancel()
        defer {
            uses -= 1
            if uses == 0 { isOutdated ? stop() : scheduleStop() }
        }
        return try await work(connect())
    }

    private func connect() async throws -> Connection {
        if let starting, process?.isRunning == true { return try await Self.wait(for: starting) }
        stop()
        let task = Task { try await load() }
        starting = task
        return try await Self.wait(for: task)
    }

    private func load() async throws -> Connection {
        do {
            return try await launch()
        } catch {
            if !Task.isCancelled { stop() }
            throw error
        }
    }

    private static func wait(for load: Task<Connection, Error>) async throws -> Connection {
        let (answers, answer) = AsyncThrowingStream.makeStream(of: Connection.self)
        Task {
            do {
                answer.yield(try await load.value)
            } catch {
                answer.finish(throwing: error)
            }
        }
        for try await connection in answers { return connection }
        throw CancellationError()
    }

    public func modelChanged() {
        if uses == 0 { stop() } else { isOutdated = true }
    }

    public func stop() {
        isOutdated = false
        starting?.cancel()
        starting = nil
        idle?.cancel()
        idle = nil
        try? lifeline?.fileHandleForWriting.close()
        lifeline = nil
        process = nil
    }

    public func keepLoaded(_ keeps: Bool) {
        guard isKept != keeps else { return }
        isKept = keeps
        if uses == 0 { scheduleStop() }
    }

    private func scheduleStop() {
        idle?.cancel()
        guard !isKept else { return }
        idle = Task { [idleLimit, weak self] in
            try? await Task.sleep(for: idleLimit)
            guard !Task.isCancelled else { return }
            await self?.stopIfIdle()
        }
    }

    private func stopIfIdle() {
        if uses == 0 { stop() }
    }

    private func launch() async throws -> Connection {
        let port = try Self.freePort()
        let connection = Connection(url: URL(string: "http://127.0.0.1:\(port)")!, key: UUID().uuidString)
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [
            "-c", Self.supervisor, "ehki", executable.path,
            "--host", "127.0.0.1", "--port", "\(port)", "--offline", "--no-ui",
        ] + arguments
        process.environment = ["LLAMA_API_KEY": connection.key, "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process
        lifeline = pipe
        let deadline = ContinuousClock.now + .seconds(60)
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            guard process.isRunning else { throw EngineError.serverStopped }
            if let (_, response) = try? await URLSession.shared.data(from: connection.url.appending(path: "health")),
               (response as? HTTPURLResponse)?.statusCode == 200
            {
                return connection
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw EngineError.serverStopped
    }

    private static let supervisor = #"""
    exec 3<&0
    "$@" </dev/null 3<&- &
    child=$!
    (cat <&3 >/dev/null; kill $child) &
    watcher=$!
    wait $child
    pkill -P $watcher
    kill $watcher
    """#

    private static func freePort() throws -> UInt16 {
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard socket >= 0 else { throw EngineError.serverStopped }
        defer { close(socket) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let result = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socket, $0, length) == 0 && getsockname(socket, $0, &length) == 0
            }
        }
        guard result else { throw EngineError.serverStopped }
        return UInt16(bigEndian: address.sin_port)
    }
}
#endif
