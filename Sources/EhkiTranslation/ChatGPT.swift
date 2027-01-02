import EhkiCore
import Foundation

public actor ChatGPT: BrowserTranslationService, AnsweringService {
    private struct TokenReply: Decodable {
        let access_token: String
        let refresh_token: String?
        let id_token: String?
        let expires_in: Double?
        let scope: String?
    }

    private struct ModelList: Decodable {
        struct Model: Decodable {
            struct Level: Decodable { let effort: String }

            let slug: String
            let display_name: String?
            let visibility: String?
            let supported_reasoning_levels: [Level]?

            private enum CodingKeys: CodingKey { case slug, display_name, visibility, supported_reasoning_levels }

            init(from decoder: any Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                slug = try values.decode(String.self, forKey: .slug)
                display_name = try? values.decode(String.self, forKey: .display_name)
                visibility = try? values.decode(String.self, forKey: .visibility)
                supported_reasoning_levels = try? values.decode([Level].self, forKey: .supported_reasoning_levels)
            }
        }

        let models: [Model]
    }

    private enum RefreshEnd: Error { case over(forgetsApp: Bool) }

    private static let endedCodes: Set<String> = [
        "invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused",
    ]
    private static let refreshesBefore: TimeInterval = 120
    private static let pauseAfterLimit: TimeInterval = 60

    private let addresses: ChatGPTAddresses
    private let secret: any SecretStore
    private let web: Web
    private let port: UInt16
    private let signInLimit: Duration
    private let retryPause: Duration
    private let now: @Sendable () -> Date
    private var saved: SavedAccount?
    private var refreshing: Task<String, any Error>?
    private var pausedUntil = Date.distantPast
    private var listener: CallbackListener?
    private var isCheckingListener = false

    public init(
        addresses: ChatGPTAddresses = .real, secret: any SecretStore = KeychainSecret(), configuration: URLSessionConfiguration = .ephemeral,
        port: UInt16 = 1455, signInLimit: Duration = .seconds(300), retryPause: Duration = .milliseconds(500),
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.addresses = addresses
        self.secret = secret
        web = Web(configuration)
        self.port = port
        self.signInLimit = signInLimit
        self.retryPause = retryPause
        self.now = now
    }

    public func account() throws -> String? {
        try load().tokens?.email
    }

    public func connect(
        asAnother: Bool, page: CallbackPage, open: @escaping @Sendable (URL) async -> Void
    ) async throws -> String {
        do {
            return try await signIn(asAnother: asAnother, page: page, open: open)
        } catch let error as SignInProblem {
            throw error
        } catch is KeychainFailure {
            throw SignInProblem.keychain
        } catch let error as URLError where error.code != .cancelled {
            throw error.isOffline ? SignInProblem.offline : .failed
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw SignInProblem.failed
        }
    }

    public func cameBack() async {
        guard let listener, !isCheckingListener else { return }
        isCheckingListener = true
        defer { isCheckingListener = false }
        await listener.listenAgainIfNeeded()
    }

    private func signIn(
        asAnother: Bool, page: CallbackPage, open: @escaping @Sendable (URL) async -> Void
    ) async throws -> String {
        var account = try load()
        if asAnother { account.registration = nil }
        try keep(account)
        let attempt = SignIn(registration: account.registration, hostID: account.hostID, addresses: addresses)
        let listener = try await CallbackListener.start(state: attempt.state, page: page, preferred: port)
        self.listener = listener
        let patience = Task { [signInLimit] in
            try await Task.sleep(for: signInLimit)
            listener.stop()
        }
        defer {
            patience.cancel()
            listener.stop()
            if self.listener === listener { self.listener = nil }
        }
        await open(attempt.page(redirect: listener.address))
        guard let answer = await listener.waitForAnswer() else {
            try Task.checkCancellation()
            throw SignInProblem.tookTooLong
        }
        let (code, clientID) = try attempt.result(of: answer)
        if account.registration == nil {
            account.registration = SavedAccount.Registration(clientID: clientID)
            try keep(account)
        }
        let (status, data) = try await web.send(form: [
            ("grant_type", "authorization_code"), ("client_id", clientID), ("code", code), ("code_verifier", attempt.verifier),
            ("redirect_uri", listener.address), ("resource", addresses.api),
        ], to: addresses.token)
        guard status == 200, let reply = try? JSONDecoder().decode(TokenReply.self, from: data), let refresh = reply.refresh_token,
              let token = reply.id_token
        else {
            if WebError(status: status, data: data).code == "invalid_client" {
                account.registration = nil
                try keep(account)
            }
            throw SignInProblem.failed
        }
        let (keyStatus, keyData) = try await web.get(addresses.keys)
        guard keyStatus == 200, let keys = try? JSONDecoder().decode(IdentityToken.Keys.self, from: keyData),
              let identity = IdentityToken(token, keys: keys, issuer: addresses.issuer, clientID: clientID, nonce: attempt.nonce, now: now())
        else { throw SignInProblem.failed }
        if let known = account.registration?.subject, known != identity.subject {
            _ = await revoke(refresh, clientID: clientID)
            throw SignInProblem.differentAccount
        }
        let granted = (reply.scope ?? answer["scope"] ?? "").split(separator: " ")
        account.registration?.subject = identity.subject
        account.registration?.needsConsent = !granted.contains(Substring(SignIn.planScope))
        guard account.registration?.needsConsent == false else {
            try keep(account)
            _ = await revoke(refresh, clientID: clientID)
            throw SignInProblem.planNotShared
        }
        try Task.checkCancellation()
        let email = identity.email ?? "ChatGPT"
        account.tokens = SavedAccount.Tokens(email: email, access: reply.access_token, refresh: refresh, expires: expiry(of: reply))
        try keep(account)
        pausedUntil = .distantPast
        return email
    }

    public func disconnect() async throws -> Bool {
        _ = try? await refreshing?.value
        var account = try load()
        guard let tokens = account.tokens else { return true }
        account.tokens = nil
        do {
            try keep(account)
        } catch {
            try secret.delete()
            saved = account
        }
        guard let clientID = account.registration?.clientID else { return true }
        return await revoke(tokens.refresh, clientID: clientID)
    }

    private func revoke(_ token: String, clientID: String) async -> Bool {
        for turn in 0..<3 {
            if turn > 0 { try? await Task.sleep(for: retryPause * turn) }
            let form = [("token", token), ("token_type_hint", "refresh_token"), ("client_id", clientID)]
            guard let (status, _) = try? await web.send(form: form, to: addresses.revoke) else { continue }
            if status == 200 { return true }
            if status < 500 { return false }
        }
        return false
    }

    public func prepare() async {
        _ = try? await accessToken()
    }

    public func models() async throws -> [TranslationModel] {
        let (status, data) = try await translating {
            try await self.authorized { try await self.web.get(self.addresses.models, token: $0) }
        }
        guard status == 200 else { throw WebError(status: status, data: data).problem }
        guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else { throw TranslationProblem.failed }
        return list.models.filter { $0.visibility == "list" }.map { model in
            let efforts = Set(model.supported_reasoning_levels?.map(\.effort) ?? [])
            return TranslationModel(
                id: model.slug, name: model.display_name ?? model.slug, efforts: TranslationEffort.allCases.filter { efforts.contains($0.rawValue) }
            )
        }
    }

    public func translate(_ text: String, with model: TranslationModel) async throws -> String {
        try await answer(to: TranslationRequest(text: text, model: model))
    }

    public nonisolated var longestQuestion: Int { AIQuestion.longestOnline }

    public func answer(_ question: AIQuestion, with model: TranslationModel) async throws -> String {
        try await answer(to: TranslationRequest(question, model: model))
    }

    private func answer(to request: TranslationRequest) async throws -> String {
        guard now() >= pausedUntil else { throw TranslationProblem.overLimit }
        do {
            return try await translating {
                var (status, answer) = try await self.ask(request)
                if status == 400, request.model.effort != nil {
                    (status, answer) = try await self.ask(request.plain())
                }
                guard status == 200 else { throw WebError(status: status, data: answer.data).problem }
                return try answer.result()
            }
        } catch TranslationProblem.overLimit {
            pausedUntil = now() + Self.pauseAfterLimit
            throw TranslationProblem.overLimit
        }
    }

    private func ask(_ request: TranslationRequest) async throws -> (Int, TranslationAnswer) {
        try await authorized { try await self.web.stream(request, to: self.addresses.responses, token: $0) }
    }

    private func translating<Value: Sendable>(_ work: () async throws -> Value) async throws -> Value {
        do {
            return try await work()
        } catch let error as URLError where error.code != .cancelled {
            throw error.isOffline ? TranslationProblem.offline : error.code == .timedOut ? .tooSlow : .failed
        } catch is KeychainFailure {
            throw TranslationProblem.failed
        }
    }

    private func authorized<Value: Sendable>(_ ask: (String) async throws -> (Int, Value)) async throws -> (Int, Value) {
        let token = try await accessToken()
        let first = try await ask(token)
        guard first.0 == 401 else { return first }
        return try await ask(accessToken(insteadOf: token))
    }

    private func accessToken(insteadOf rejected: String? = nil) async throws -> String {
        if let refreshing { return try await refreshing.value }
        let account = try load()
        guard let tokens = account.tokens, let clientID = account.registration?.clientID else { throw TranslationProblem.signedOut }
        if tokens.access != rejected, tokens.expires > now() + Self.refreshesBefore { return tokens.access }
        let task = Task {
            defer { refreshing = nil }
            do {
                return try await refresh(tokens, clientID: clientID)
            } catch let error where !(error is RefreshEnd) && tokens.access != rejected && tokens.expires > now() {
                return tokens.access
            } catch RefreshEnd.over(let forgetsApp) {
                if var account = saved, account.tokens == tokens {
                    account.tokens = nil
                    if forgetsApp { account.registration = nil }
                    try? keep(account)
                }
                throw TranslationProblem.signedOut
            }
        }
        refreshing = task
        return try await task.value
    }

    private func refresh(_ tokens: SavedAccount.Tokens, clientID: String) async throws -> String {
        let (status, data) = try await web.send(form: [
            ("grant_type", "refresh_token"), ("client_id", clientID), ("refresh_token", tokens.refresh), ("resource", addresses.api),
        ], to: addresses.token)
        guard status == 200 else {
            let error = WebError(status: status, data: data)
            if error.code == "invalid_client" { throw RefreshEnd.over(forgetsApp: true) }
            if let code = error.code, Self.endedCodes.contains(code) { throw RefreshEnd.over(forgetsApp: false) }
            throw TranslationProblem.failed
        }
        guard let reply = try? JSONDecoder().decode(TokenReply.self, from: data) else { throw TranslationProblem.failed }
        guard var account = saved, account.tokens == tokens else { throw TranslationProblem.signedOut }
        account.tokens = SavedAccount.Tokens(
            email: tokens.email, access: reply.access_token, refresh: reply.refresh_token ?? tokens.refresh, expires: expiry(of: reply)
        )
        saved = account
        try? keep(account)
        return reply.access_token
    }

    private func expiry(of reply: TokenReply) -> Date { now() + (reply.expires_in ?? 3600) }

    private func load() throws -> SavedAccount {
        if let saved { return saved }
        let account = try secret.read().flatMap { try? JSONDecoder().decode(SavedAccount.self, from: $0) } ?? SavedAccount()
        saved = account
        return account
    }

    private func keep(_ account: SavedAccount) throws {
        try secret.write(JSONEncoder().encode(account))
        saved = account
    }
}
