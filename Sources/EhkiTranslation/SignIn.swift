import CryptoKit
import Foundation

public enum SignInProblem: Error, Equatable, Sendable {
    case declined
    case planNotShared
    case differentAccount
    case offline
    case tookTooLong
    case keychain
    case keyRefused
    case notInstalled
    case programSignedOut
    case failed
}

struct SignIn: Sendable {
    static let firstClientID = "dynamic_agent_client"
    static let planScope = "chatgpt.tokens.use.direct"
    static let scopes = "openid profile email offline_access resource.invoke " + planScope
    static let appName = "Ehki"

    let state = Self.random()
    let nonce = Self.random()
    let verifier = Self.random()
    let registration: SavedAccount.Registration?
    let hostID: String
    let addresses: ChatGPTAddresses

    var challenge: String { Data(SHA256.hash(data: Data(verifier.utf8))).base64URL }

    func page(redirect: String) -> URL {
        var items = [
            ("client_id", registration?.clientID ?? Self.firstClientID), ("ext_agent_host_id", hostID), ("response_type", "code"),
            ("redirect_uri", redirect), ("scope", Self.scopes), ("resource", addresses.api), ("state", state), ("nonce", nonce),
            ("code_challenge_method", "S256"), ("code_challenge", challenge),
        ]
        if registration == nil { items.append(("agent_name_hint", Self.appName)) }
        if registration?.needsConsent == true { items.append(("prompt", "consent")) }
        return URL(string: addresses.authorize.absoluteString + "?" + Form.encode(items))!
    }

    func result(of answer: [String: String]) throws -> (code: String, clientID: String) {
        guard answer["state"] == state else { throw SignInProblem.failed }
        if let issuer = answer["iss"], issuer != addresses.issuer { throw SignInProblem.failed }
        if let error = answer["error"] { throw error == "access_denied" ? SignInProblem.declined : .failed }
        guard let code = answer["code"], !code.isEmpty else { throw SignInProblem.failed }
        let given = answer["client_id"].flatMap { $0.isEmpty ? nil : $0 }
        if let registration {
            guard given == nil || given == registration.clientID else { throw SignInProblem.failed }
            return (code, registration.clientID)
        }
        guard let given, given != Self.firstClientID else { throw SignInProblem.failed }
        return (code, given)
    }

    private static func random() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64URL
    }
}

enum Form {
    private static let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func encode(_ items: [(String, String)]) -> String {
        items.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&")
    }

    static func decode(_ query: Substring) -> [String: String] {
        let pairs = query.split(separator: "&").map { pair -> (String, String) in
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map {
                $0.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? ""
            }
            return (parts[0], parts.count > 1 ? parts[1] : "")
        }
        return Dictionary(pairs) { first, _ in first }
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    init?(base64URL text: some StringProtocol) {
        let plain = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }
}
