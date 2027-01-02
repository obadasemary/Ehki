import EhkiCore
import Foundation

public struct TranslationAPI: Sendable {
    let secretService: String
    let secretLabel: String
    let headers: @Sendable (_ key: String) -> [String: String]
    let modelsURL: URL
    let models: @Sendable (Data) throws -> [TranslationModel]
    let translateURL: URL
    let question: @Sendable (_ instructions: String, _ text: String, _ model: TranslationModel) throws -> Data
    let answer: @Sendable (Data) throws -> String
    let problem: @Sendable (_ status: Int, _ data: Data) -> TranslationProblem

    public var secret: KeychainSecret { KeychainSecret(service: secretService, label: secretLabel) }
}

public actor KeyAccount: KeyTranslationService, AnsweringService {
    private let api: TranslationAPI
    private let secret: any SecretStore
    private let web: Web
    private var saved: String?

    public init(_ api: TranslationAPI, secret: (any SecretStore)? = nil, configuration: URLSessionConfiguration = .ephemeral) {
        self.api = api
        self.secret = secret ?? api.secret
        web = Web(configuration, patience: 120)
    }

    public func account() throws -> String? {
        try key().map(Self.ending)
    }

    public func connect(key: String) async throws -> String {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.count >= 8, key.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) else { throw SignInProblem.keyRefused }
        do {
            _ = try await models(with: key)
            try Task.checkCancellation()
            try secret.write(Data(key.utf8))
        } catch let problem as TranslationProblem {
            throw switch problem {
            case .signedOut, .notAllowed: SignInProblem.keyRefused
            case .offline: SignInProblem.offline
            case .tooSlow: SignInProblem.tookTooLong
            default: SignInProblem.failed
            }
        } catch is KeychainFailure {
            throw SignInProblem.keychain
        }
        saved = key
        return Self.ending(key)
    }

    public func disconnect() throws -> Bool {
        try secret.delete()
        saved = nil
        return true
    }

    public func prepare() {
        _ = try? key()
    }

    public func models() async throws -> [TranslationModel] {
        try await models(with: savedKey())
    }

    public func translate(_ text: String, with model: TranslationModel) async throws -> String {
        try await TranslationRequest.unwrapped(ask(TranslationRequest.instructions, TranslationRequest.wrapped(text), model))
    }

    public nonisolated var longestQuestion: Int { AIQuestion.longestOnline }

    public func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String {
        try await ask(question.instructions, question.text, model, patience: 300)
    }

    private func ask(_ instructions: String, _ text: String, _ model: TranslationModel, patience: TimeInterval? = nil) async throws -> String {
        var request = try request(api.translateURL, key: savedKey())
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try api.question(instructions, text, model)
        if let patience { request.timeoutInterval = patience }
        return try await api.answer(send(request))
    }

    private func models(with key: String) async throws -> [TranslationModel] {
        try await api.models(send(request(api.modelsURL, key: key)))
    }

    private func request(_ url: URL, key: String) -> URLRequest {
        var request = web.request(url)
        for (name, value) in api.headers(key) { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        do {
            let (status, data) = try await web.send(request)
            guard status == 200 else { throw api.problem(status, data) }
            return data
        } catch let error as URLError where error.code != .cancelled {
            throw error.isOffline ? TranslationProblem.offline : error.code == .timedOut ? .tooSlow : .failed
        }
    }

    private func savedKey() throws -> String {
        do {
            guard let key = try key() else { throw TranslationProblem.signedOut }
            return key
        } catch is KeychainFailure {
            throw TranslationProblem.failed
        }
    }

    private func key() throws -> String? {
        if let saved { return saved }
        saved = try secret.read().map { String(decoding: $0, as: UTF8.self) }
        return saved
    }

    private static func ending(_ key: String) -> String { "…" + key.suffix(4) }
}
