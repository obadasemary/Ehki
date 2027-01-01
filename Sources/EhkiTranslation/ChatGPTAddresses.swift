import Foundation

public struct ChatGPTAddresses: Sendable {
    public let issuer: String
    public let api: String

    public static let real = ChatGPTAddresses(issuer: "https://auth.openai.com", api: "https://api.openai.com/v1")
    public static let nowhere = ChatGPTAddresses(issuer: "https://nowhere.invalid", api: "https://nowhere.invalid/v1")
    public static let usage = URL(string: "https://chatgpt.com/settings/usage")!

    public init(issuer: String, api: String) {
        self.issuer = issuer
        self.api = api
    }

    var authorize: URL { URL(string: issuer + "/api/accounts/authorize")! }
    var token: URL { URL(string: issuer + "/api/accounts/oauth/token")! }
    var revoke: URL { URL(string: issuer + "/api/accounts/oauth/revoke")! }
    var keys: URL { URL(string: issuer + "/.well-known/jwks.json")! }
    var models: URL { URL(string: api + "/models")! }
    var responses: URL { URL(string: api + "/responses")! }
}
