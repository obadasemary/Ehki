import EhkiCore
import Foundation

struct Web: Sendable {
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest
        ) async -> URLRequest? { nil }
    }

    private static let longestError = 65_536
    private let session: URLSession

    init(_ configuration: URLSessionConfiguration, patience: TimeInterval = 20) {
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = patience
        session = URLSession(configuration: configuration, delegate: NoRedirects(), delegateQueue: nil)
    }

    func get(_ url: URL, token: String? = nil) async throws -> (Int, Data) {
        try await send(request(url, token: token))
    }

    func send(form: [(String, String)], to url: URL) async throws -> (Int, Data) {
        var request = request(url, token: nil)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Form.encode(form).utf8)
        return try await send(request)
    }

    func stream(_ body: TranslationRequest, to url: URL, token: String) async throws -> (Int, TranslationAnswer) {
        var request = request(url, token: token)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try body.data()
        if let patience = body.patience { request.timeoutInterval = patience }
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        var answer = TranslationAnswer()
        var line = Data()
        for try await byte in bytes {
            guard status == 200 else {
                answer.data.append(byte)
                if answer.data.count >= Self.longestError { break }
                continue
            }
            guard byte == 0x0A else {
                line.append(byte)
                continue
            }
            answer.read(line)
            line.removeAll(keepingCapacity: true)
            if answer.isOver { break }
        }
        if status == 200 { answer.read(line) }
        return (status, answer)
    }

    func request(_ url: URL, token: String? = nil) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Ehki", forHTTPHeaderField: "User-Agent")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return request
    }

    func send(_ request: URLRequest) async throws -> (Int, Data) {
        let (data, response) = try await session.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
}

struct WebError {
    private struct Body: Decodable {
        struct Detail: Decodable { let code: String? }
        enum Kind: Decodable {
            case name(String)
            case detail(Detail)

            init(from decoder: any Decoder) throws {
                let value = try decoder.singleValueContainer()
                self = try (try? value.decode(String.self)).map(Self.name) ?? .detail(value.decode(Detail.self))
            }
        }

        let error: Kind?
    }

    let status: Int
    let code: String?

    init(status: Int, code: String?) {
        self.status = status
        self.code = code
    }

    init(status: Int, data: Data) {
        self.status = status
        code = switch (try? JSONDecoder().decode(Body.self, from: data))?.error {
        case let .name(name): name
        case let .detail(detail): detail.code
        case nil: nil
        }
    }

    var problem: TranslationProblem {
        switch code {
        case "subscription_sharing_usage_limit_exceeded": return .overLimit
        case "subscription_sharing_user_not_eligible": return .notAllowed
        default: break
        }
        return switch status {
        case 401, 403: .notAllowed
        case 429: .overLimit
        default: .failed
        }
    }
}

extension URLError {
    var isOffline: Bool {
        [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed,
         .internationalRoamingOff].contains(code)
    }
}
