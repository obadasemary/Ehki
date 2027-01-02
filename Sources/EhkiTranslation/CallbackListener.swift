import EhkiCore
import Foundation
import Network
import Synchronization

final class CallbackListener: Sendable {
    static let path = "/auth/callback"
    private static let longestRequest = 32_768

    let port: UInt16
    let listener: Mutex<NWListener?>
    private let state: String
    private let page: String
    private let queue = DispatchQueue(label: "app.ehki.sign-in")
    private let connections = Mutex<[NWConnection]>([])
    private let answers: AsyncStream<[String: String]>
    private let answer: AsyncStream<[String: String]>.Continuation
    private let serving = Mutex<Task<Void, Never>?>(nil)

    var address: String { "http://127.0.0.1:\(port)\(Self.path)" }

    static func start(state: String, page: CallbackPage, preferred: UInt16) async throws -> CallbackListener {
        for port in [preferred, 0] {
            if let listener = try? await CallbackListener(state: state, page: page, port: port) { return listener }
        }
        throw SignInProblem.failed
    }

    private init(state: String, page: CallbackPage, port: UInt16) async throws {
        let (listener, found, arrivals) = try await Self.open(port, on: queue)
        self.port = found
        self.listener = Mutex(listener)
        self.state = state
        self.page = Self.html(page)
        (answers, answer) = AsyncStream.makeStream()
        serve(arrivals)
    }

    private static func open(
        _ port: UInt16, again: Bool = false, on queue: DispatchQueue
    ) async throws -> (NWListener, UInt16, AsyncStream<NWConnection>) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        parameters.allowLocalEndpointReuse = again
        #if os(macOS)
        parameters.acceptLocalOnly = true
        #endif
        let listener = try NWListener(using: parameters)
        let (opened, opening) = AsyncStream.makeStream(of: UInt16?.self)
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready: opening.yield(listener?.port?.rawValue)
            case .failed, .waiting, .cancelled: opening.yield(nil)
            default: break
            }
        }
        let (arrivals, arrival) = AsyncStream.makeStream(of: NWConnection.self)
        listener.newConnectionHandler = { arrival.yield($0) }
        listener.start(queue: queue)
        guard let found = await opened.first(where: { _ in true }) ?? nil else {
            listener.cancel()
            throw SignInProblem.failed
        }
        return (listener, found, arrivals)
    }

    func listenAgainIfNeeded() async {
        guard listener.withLock({ $0 != nil }), await !isAnswering() else { return }
        listener.withLock { $0?.cancel() }
        guard let (new, _, arrivals) = try? await Self.open(port, again: true, on: queue) else { return stop() }
        let isWanted = listener.withLock { listener in
            guard listener != nil else { return false }
            listener = new
            return true
        }
        if isWanted { serve(arrivals) } else { new.cancel() }
    }

    func isAnswering() async -> Bool {
        let connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        let (results, result) = AsyncStream.makeStream(of: Bool.self)
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready: result.yield(true)
            case .failed, .waiting, .cancelled: result.yield(false)
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 1) { result.yield(false) }
        defer { connection.cancel() }
        return await results.first { _ in true } ?? false
    }

    private func serve(_ arrivals: AsyncStream<NWConnection>) {
        serving.withLock {
            $0?.cancel()
            $0 = Task { for await connection in arrivals { serve(connection) } }
        }
    }

    func waitForAnswer() async -> [String: String]? {
        await answers.first { _ in true }
    }

    func stop() {
        listener.withLock { listener in
            listener?.cancel()
            listener = nil
        }
        serving.withLock { $0?.cancel() }
        answer.finish()
        connections.withLock { open in
            open.forEach { $0.cancel() }
            open = []
        }
    }

    private func serve(_ connection: NWConnection) {
        connections.withLock { $0.append(connection) }
        connection.start(queue: queue)
        read(connection, Data())
    }

    private func read(_ connection: NWConnection, _ before: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: Self.longestRequest) { [weak self] data, _, isOver, error in
            guard let self, error == nil else { return connection.cancel() }
            let request = before + (data ?? Data())
            if request.range(of: Data("\r\n\r\n".utf8)) != nil {
                reply(to: request, on: connection)
            } else if isOver || request.count > Self.longestRequest {
                connection.cancel()
            } else {
                read(connection, request)
            }
        }
    }

    private func reply(to request: Data, on connection: NWConnection) {
        let found = Self.answer(in: request).flatMap { $0["state"] == state ? $0 : nil }
        let (status, body) = found == nil ? ("404 Not Found", "") : ("200 OK", page)
        let head = [
            "HTTP/1.1 \(status)", "Content-Type: text/html; charset=utf-8", "Content-Length: \(body.utf8.count)", "Cache-Control: no-store",
            "Referrer-Policy: no-referrer", "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'", "Connection: close",
        ].joined(separator: "\r\n")
        connection.send(content: Data("\(head)\r\n\r\n\(body)".utf8), isComplete: true, completion: .contentProcessed { [answer] _ in
            if let found { answer.yield(found) } else { connection.cancel() }
        })
    }

    static func answer(in request: Data) -> [String: String]? {
        let line = String(decoding: request.prefix { $0 != 0x0D }, as: UTF8.self).split(separator: " ")
        guard line.count == 3, line[0] == "GET" else { return nil }
        let target = line[1].split(separator: "?", maxSplits: 1)
        guard target.count == 2, target[0] == path else { return nil }
        return Form.decode(target[1])
    }

    private static func html(_ page: CallbackPage) -> String {
        func safe(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        return """
        <!doctype html><html dir="\(page.isRightToLeft ? "rtl" : "ltr")"><meta charset="utf-8"><meta name="color-scheme" content="light dark">\
        <title>\(safe(page.title))</title><body style="font:17px -apple-system,sans-serif;text-align:center;margin-top:22vh">\
        <h1 style="font-size:24px">\(safe(page.title))</h1><p>\(safe(page.detail))</p></body></html>
        """
    }
}
