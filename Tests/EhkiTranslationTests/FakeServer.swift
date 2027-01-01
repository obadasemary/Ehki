import EhkiCore
@testable import EhkiTranslation
import Foundation
import Security
import Synchronization

struct Reply: Sendable {
    var status = 200
    var body = ""
    var pieces: [String] = []
    var pause = Duration.zero
    var failure: URLError.Code?

    static func json(_ object: [String: Any], status: Int = 200) -> Reply {
        Reply(status: status, body: String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self))
    }

    static func events(_ events: [[String: Any]], pause: Duration = .zero) -> Reply {
        Reply(pieces: events.map { event in
            let data = try! JSONSerialization.data(withJSONObject: event, options: .withoutEscapingSlashes)
            return "event: \(event["type"]!)\ndata: \(String(decoding: data, as: UTF8.self))\n\n"
        }, pause: pause)
    }

    static func translation(_ text: String) -> Reply {
        events([
            ["type": "response.created"], ["type": "response.output_text.delta", "delta": String(text.prefix(3))],
            ["type": "response.output_text.delta", "delta": String(text.dropFirst(3))], ["type": "response.completed", "response": ["id": "r"]],
        ])
    }
}

struct Asked: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    var form: [String: String] { Form.decode(Substring(String(decoding: body, as: UTF8.self))) }
    var json: [String: Any] { (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:] }
}

final class FakeServer: Sendable {
    typealias Answer = @Sendable (Asked) -> Reply

    private static let servers = Mutex<[String: FakeServer]>([:])
    static func find(_ host: String?) -> FakeServer? { servers.withLock { $0[host ?? ""] } }

    let host = UUID().uuidString.lowercased() + ".test"
    private let answers = Mutex<[String: Answer]>([:])
    private let seen = Mutex<[Asked]>([])
    private let stops = Mutex(0)

    init() { Self.servers.withLock { $0[host] = self } }

    var addresses: ChatGPTAddresses { ChatGPTAddresses(issuer: "https://\(host)", api: "https://\(host)/v1") }
    var configuration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeWeb.self]
        return configuration
    }

    func on(_ path: String, _ answer: @escaping Answer) { answers.withLock { $0[path] = answer } }
    func on(_ path: String, _ reply: Reply) { on(path) { _ in reply } }
    func asked(_ path: String) -> [Asked] { seen.withLock { $0.filter { $0.path == path } } }
    var all: [Asked] { seen.withLock { $0 } }
    var stopped: Int { stops.withLock { $0 } }

    fileprivate func answer(_ asked: Asked) -> Reply {
        seen.withLock { $0.append(asked) }
        return answers.withLock { $0[asked.path] }?(asked) ?? Reply(status: 404)
    }

    fileprivate func stop() { stops.withLock { $0 += 1 } }
}

private final class FakeWeb: URLProtocol, @unchecked Sendable {
    private let sending = Mutex<Task<Void, Never>?>(nil)

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let server = FakeServer.find(url.host) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let reply = server.answer(Asked(method: request.httpMethod ?? "", path: url.path, headers: request.allHTTPHeaderFields ?? [:], body: body()))
        if let failure = reply.failure {
            client?.urlProtocol(self, didFailWithError: URLError(failure))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: ["Content-Type": "text/event-stream"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if reply.pieces.isEmpty {
            client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let task = Task { @Sendable [self] in await send(reply) }
        sending.withLock { $0 = task }
    }

    private func send(_ reply: Reply) async {
        for piece in reply.pieces {
            try? await Task.sleep(for: reply.pause)
            guard !Task.isCancelled else { return }
            client?.urlProtocol(self, didLoad: Data(piece.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        sending.withLock { $0?.cancel() }
        FakeServer.find(request.url?.host)?.stop()
    }

    private func body() -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return data }
            data.append(contentsOf: buffer.prefix(count))
        }
    }
}

struct SigningKey: @unchecked Sendable {
    static let shared = SigningKey()
    let key: SecKey

    init() { key = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil)! }

    var keys: Reply {
        let der = [UInt8](SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data)
        var place = 0
        func length() -> Int {
            place += 1
            let first = Int(der[place])
            place += 1
            guard first >= 0x80 else { return first }
            defer { place += first - 0x80 }
            return der[place..<(place + first - 0x80)].reduce(0) { $0 << 8 | Int($1) }
        }
        func number() -> String {
            let size = length()
            defer { place += size }
            return Data(der[place..<(place + size)].drop { $0 == 0 }).base64URL
        }
        _ = length()
        let n = number()
        return .json(["keys": [["kid": "one", "kty": "RSA", "alg": "RS256", "use": "sig", "n": n, "e": number()]]])
    }

    func token(_ claims: [String: any Sendable], alg: String = "RS256") -> String {
        func part(_ object: [String: any Sendable]) -> String { try! JSONSerialization.data(withJSONObject: object).base64URL }
        let signed = part(["alg": alg, "kid": "one"]) + "." + part(claims)
        let signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(signed.utf8) as CFData, nil)! as Data
        return signed + "." + signature.base64URL
    }
}

final class Clock: Sendable {
    private let time = Mutex(Date(timeIntervalSince1970: 1_800_000_000))
    var now: Date { time.withLock { $0 } }
    func move(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}
