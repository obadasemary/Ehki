import CryptoKit
import EhkiCore
@testable import EhkiTranslation
import Foundation
import Synchronization
import Testing

final class SignInTests: Sendable {
    private let server = FakeServer()
    private let secret = MemorySecret()
    private let clock = Clock()
    private let pages = Mutex<[[String: String]]>([])

    private func chatGPT(limit: Duration = .seconds(20)) -> ChatGPT {
        ChatGPT(
            addresses: server.addresses, secret: secret, configuration: server.configuration, port: 0, signInLimit: limit,
            retryPause: .milliseconds(1), now: { [clock] in clock.now }
        )
    }

    private func stored() throws -> SavedAccount {
        try JSONDecoder().decode(SavedAccount.self, from: #require(secret.read()))
    }

    private struct Browser {
        var client: String? = "oaiapp_1"
        var subject = "person-1"
        var scope: String? = SignIn.scopes
        var changes: [String: String?] = [:]
        var claims: [String: any Sendable] = [:]
        var alg = "RS256"
    }

    private func connect(_ account: ChatGPT, _ browser: Browser = Browser(), asAnother: Bool = false) async throws -> String {
        server.on("/.well-known/jwks.json", SigningKey.shared.keys)
        server.on("/api/accounts/oauth/revoke", Reply())
        let page = CallbackPage(title: "Back to <Ehki>", detail: "Close this page")
        return try await account.connect(asAnother: asAnother, page: page) { [self] url in
            let asked = Form.decode(Substring(url.query(percentEncoded: true) ?? ""))
            pages.withLock { $0.append(asked) }
            server.on("/api/accounts/oauth/token") { [server, clock] form in
                var claims: [String: any Sendable] = [
                    "iss": server.addresses.issuer, "aud": form.form["client_id"]!, "sub": browser.subject, "email": "someone@example.com",
                    "exp": clock.now.timeIntervalSince1970 + 3600, "nonce": asked["nonce"]!,
                ]
                claims.merge(browser.claims) { $1 }
                var reply: [String: any Sendable] = [
                    "access_token": "access-1", "refresh_token": "refresh-1", "expires_in": 3600, "token_type": "Bearer",
                    "id_token": SigningKey.shared.token(claims, alg: browser.alg),
                ]
                reply["scope"] = browser.scope
                return .json(reply)
            }
            var answer: [String: String?] = ["code": "the-code", "state": asked["state"]!, "client_id": browser.client]
            answer.merge(browser.changes) { $1 }
            let query = Form.encode(answer.compactMap { name, value in value.map { (name, $0) } })
            Task { _ = try? await URLSession.shared.data(from: URL(string: asked["redirect_uri"]! + "?" + query)!) }
        }
    }

    @Test func theFirstSignInFollowsTheRules() async throws {
        let account = chatGPT()
        #expect(try await account.account() == nil)
        #expect(try await connect(account) == "someone@example.com")
        let page = try #require(pages.withLock { $0.first })
        #expect(page["client_id"] == "dynamic_agent_client")
        #expect(page["agent_name_hint"] == "Ehki")
        #expect(page["response_type"] == "code")
        #expect(page["code_challenge_method"] == "S256")
        #expect(page["scope"] == "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct")
        #expect(page["resource"] == server.addresses.api)
        #expect(page["prompt"] == nil)
        #expect(page["redirect_uri"]?.wholeMatch(of: /http:\/\/127\.0\.0\.1:\d+\/auth\/callback/) != nil)
        #expect(page["ext_agent_host_id"]?.wholeMatch(of: /urn:uuid:[0-9a-f-]{36}/) != nil)
        let form = try #require(server.asked("/api/accounts/oauth/token").first?.form)
        #expect(form["grant_type"] == "authorization_code")
        #expect(form["client_id"] == "oaiapp_1")
        #expect(form["code"] == "the-code")
        #expect(form["redirect_uri"] == page["redirect_uri"])
        #expect(form["resource"] == server.addresses.api)
        #expect(Data(SHA256.hash(data: Data(form["code_verifier"]!.utf8))).base64URL == page["code_challenge"])
        #expect(form["client_secret"] == nil)
        let saved = try stored()
        #expect(saved.hostID == page["ext_agent_host_id"])
        #expect(saved.registration == .init(clientID: "oaiapp_1", subject: "person-1"))
        #expect(saved.tokens?.refresh == "refresh-1")
        #expect(try await chatGPT().account() == "someone@example.com")
    }

    @Test func everySignInUsesFreshSecrets() {
        let attempts = (0..<2).map { _ in SignIn(registration: nil, hostID: "h", addresses: server.addresses) }
        #expect(Set(attempts.flatMap { [$0.state, $0.nonce, $0.verifier] }).count == 6)
        #expect(attempts.allSatisfy { (43...128).contains($0.verifier.count) })
    }

    @Test func signingOutRemovesTheTokensAndKeepsTheRegistration() async throws {
        let account = chatGPT()
        _ = try await connect(account)
        #expect(try await account.disconnect())
        let form = try #require(server.asked("/api/accounts/oauth/revoke").first?.form)
        #expect(form == ["token": "refresh-1", "token_type_hint": "refresh_token", "client_id": "oaiapp_1"])
        #expect(try await account.account() == nil)
        let text = String(decoding: try #require(secret.read()), as: UTF8.self)
        for gone in ["access-1", "refresh-1", "someone@example.com"] { #expect(!text.contains(gone)) }
        await #expect(throws: TranslationProblem.signedOut) { try await account.models() }

        var back = Browser()
        back.client = nil
        _ = try await connect(account, back)
        let page = try #require(pages.withLock { $0.last })
        #expect(page["client_id"] == "oaiapp_1")
        #expect(page["agent_name_hint"] == nil)
        #expect(page["ext_agent_host_id"] == (try stored()).hostID)
    }

    @Test func signingOutWithoutTheServerStillRemovesTheTokens() async throws {
        let account = chatGPT()
        _ = try await connect(account)
        server.on("/api/accounts/oauth/revoke", Reply(status: 503))
        #expect(try await !account.disconnect())
        #expect(server.asked("/api/accounts/oauth/revoke").count == 3)
        #expect(try stored().tokens == nil)
    }

    @Test func anotherAccountStartsANewRegistration() async throws {
        let account = chatGPT()
        _ = try await connect(account)
        _ = try await account.disconnect()
        var other = Browser()
        other.subject = "person-2"
        await #expect(throws: SignInProblem.differentAccount) { try await connect(account, other) }
        #expect(try stored().tokens == nil)
        other.client = "oaiapp_2"
        _ = try await connect(account, other, asAnother: true)
        #expect(pages.withLock { $0.last?["client_id"] } == "dynamic_agent_client")
        #expect(try stored().registration == .init(clientID: "oaiapp_2", subject: "person-2"))
    }

    @Test func aWrongStateIsIgnored() async throws {
        let account = chatGPT(limit: .milliseconds(400))
        var browser = Browser()
        browser.changes = ["state": "someone-else"]
        await #expect(throws: SignInProblem.tookTooLong) { try await connect(account, browser) }
        #expect(server.asked("/api/accounts/oauth/token").isEmpty)
    }

    @Test func refusingInTheBrowserStopsThere() async throws {
        let account = chatGPT()
        var browser = Browser()
        browser.changes = ["error": "access_denied", "code": nil, "client_id": nil]
        await #expect(throws: SignInProblem.declined) { try await connect(account, browser) }
        #expect(server.all.isEmpty)
    }

    @Test(arguments: [["iss": "https://elsewhere.test"], ["client_id": nil], ["client_id": "dynamic_agent_client"], ["code": nil]] as [[String: String?]])
    func aDamagedAnswerIsRefused(changes: [String: String?]) async {
        let account = chatGPT()
        var browser = Browser()
        browser.changes = changes
        await #expect(throws: SignInProblem.failed) { try await connect(account, browser) }
        #expect(server.asked("/api/accounts/oauth/token").isEmpty)
    }

    @Test(arguments: [["iss": "https://elsewhere.test"], ["aud": "oaiapp_9"], ["exp": 1_700_000_000], ["nonce": "old"]] as [[String: any Sendable]])
    func anIdentityThatDoesNotMatchIsRefused(claims: [String: any Sendable]) async throws {
        let account = chatGPT()
        var browser = Browser()
        browser.claims = claims
        await #expect(throws: SignInProblem.failed) { try await connect(account, browser) }
        #expect(try stored().tokens == nil)
    }

    @Test func aForgedIdentityIsRefused() async throws {
        let keys = try JSONDecoder().decode(IdentityToken.Keys.self, from: Data(SigningKey.shared.keys.body.utf8))
        let claims: [String: any Sendable] = ["iss": "i", "aud": ["c"], "sub": "s", "exp": 1_900_000_000, "nonce": "n"]
        func read(_ token: String) -> IdentityToken? {
            IdentityToken(token, keys: keys, issuer: "i", clientID: "c", nonce: "n", now: clock.now)
        }
        #expect(read(SigningKey.shared.token(claims))?.subject == "s")
        #expect(read(SigningKey().token(claims)) == nil)
        #expect(read(SigningKey.shared.token(claims, alg: "none")) == nil)
        #expect(read("a.b") == nil)
    }

    @Test func withoutThePlanPermissionNothingIsKept() async throws {
        let account = chatGPT()
        var browser = Browser()
        browser.scope = "openid profile email"
        await #expect(throws: SignInProblem.planNotShared) { try await connect(account, browser) }
        #expect(try stored().tokens == nil)
        #expect(server.asked("/api/accounts/oauth/revoke").count == 1)
        _ = try await connect(account)
        #expect(pages.withLock { $0.last?["prompt"] } == "consent")
        #expect(try stored().registration?.needsConsent == false)
    }

    @Test func aCancelledSignInEndsAtOnce() async throws {
        let account = chatGPT()
        let (opened, opening) = AsyncStream.makeStream(of: Void.self)
        let connecting = Task {
            try await account.connect(asAnother: false, page: CallbackPage(title: "", detail: "")) { _ in opening.yield() }
        }
        _ = await opened.first { _ in true }
        connecting.cancel()
        await #expect(throws: CancellationError.self) { try await connecting.value }
    }

    @Test func thePageIsServedOnlyForTheRightAnswer() async throws {
        let listener = try await CallbackListener.start(state: "s", page: CallbackPage(title: "A <b>", detail: "d"), preferred: 0)
        defer { listener.stop() }
        func get(_ text: String) async throws -> (Int, String) {
            let (data, response) = try await URLSession(configuration: .ephemeral).data(from: URL(string: text)!)
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, String(decoding: data, as: UTF8.self))
        }
        #expect(try await get("http://127.0.0.1:\(listener.port)/favicon.ico").0 == 404)
        #expect(try await get(listener.address + "?state=x&code=1").0 == 404)
        let (status, page) = try await get(listener.address + "?state=s&code=1")
        #expect(status == 200)
        #expect(page.contains("A &lt;b>") && !page.contains("<b>"))
        #expect(await listener.waitForAnswer()?["code"] == "1")
    }

    @Test func aBusyPortIsReplaced() async throws {
        let page = CallbackPage(title: "", detail: "")
        let first = try await CallbackListener.start(state: "a", page: page, preferred: 0)
        let second = try await CallbackListener.start(state: "b", page: page, preferred: first.port)
        #expect(first.port != second.port)
        first.stop()
        second.stop()
    }

    @Test func theKeychainKeepsReplacesAndForgets() throws {
        let secret = KeychainSecret(service: "io.github.obadasemary.ehki.tests.\(UUID().uuidString)", label: "Ehki test")
        defer { try? secret.delete() }
        do { try secret.write(Data("one".utf8)) } catch is KeychainFailure { return }
        try secret.write(Data("two".utf8))
        #expect(try secret.read() == Data("two".utf8))
        try secret.delete()
        #expect(try secret.read() == nil)
        try secret.delete()
    }

    @Test func aBrokenKeychainDoesNotConnect() async {
        let account = ChatGPT(addresses: server.addresses, secret: BrokenSecret(), configuration: server.configuration, port: 0)
        await #expect(throws: SignInProblem.keychain) { try await connect(account) }
        #expect(server.all.isEmpty)
    }
}

private struct BrokenSecret: SecretStore {
    func read() throws -> Data? { throw KeychainFailure(status: errSecInteractionNotAllowed) }
    func write(_: Data) throws { throw KeychainFailure(status: errSecInteractionNotAllowed) }
    func delete() throws { throw KeychainFailure(status: errSecInteractionNotAllowed) }
}

extension SignInTests {
    private func listener(_ port: UInt16 = 0) async throws -> CallbackListener {
        try await CallbackListener.start(state: "s", page: CallbackPage(title: "", detail: ""), preferred: port)
    }

    @Test func aPortThatWasTakenAwayIsOpenedAgain() async throws {
        let listener = try await listener()
        let address = listener.address
        #expect(await listener.isAnswering())
        listener.listener.withLock { $0?.cancel() }
        while await listener.isAnswering() { try await Task.sleep(for: .milliseconds(10)) }
        await listener.listenAgainIfNeeded()
        #expect(listener.address == address)
        async let answer = listener.waitForAnswer()
        _ = try await URLSession.shared.data(from: URL(string: address + "?state=s&code=c")!)
        #expect(await answer?["code"] == "c")
        listener.stop()
    }

    @Test func aPortThatStillWorksIsLeftAlone() async throws {
        let listener = try await listener()
        let before = listener.listener.withLock { $0.map(ObjectIdentifier.init) }
        await listener.listenAgainIfNeeded()
        #expect(listener.listener.withLock { $0.map(ObjectIdentifier.init) } == before)
        listener.stop()
        await listener.listenAgainIfNeeded()
        #expect(listener.listener.withLock { $0 == nil })
    }

    @Test func aPortThatCannotBeOpenedAgainEndsTheWait() async throws {
        let listener = try await listener()
        listener.listener.withLock { $0?.cancel() }
        while await listener.isAnswering() { try await Task.sleep(for: .milliseconds(10)) }
        let taker = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(taker) }
        var place = sockaddr_in()
        place.sin_family = sa_family_t(AF_INET)
        place.sin_port = listener.port.bigEndian
        place.sin_addr.s_addr = inet_addr("127.0.0.1")
        var reuse: Int32 = 1
        setsockopt(taker, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        let bound = withUnsafePointer(to: &place) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(taker, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        #expect(bound == 0)
        await listener.listenAgainIfNeeded()
        #expect(await listener.waitForAnswer() == nil)
    }

    @Test func comingBackInTheMiddleDoesNotDisturbTheSignIn() async throws {
        let account = chatGPT()
        await account.cameBack()
        async let email = connect(account)
        await account.cameBack()
        #expect(try await email == "someone@example.com")
    }
}
