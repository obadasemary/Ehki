import Foundation
import Security

struct IdentityToken: Sendable {
    struct Keys: Decodable {
        struct Key: Decodable {
            let kid: String?
            let kty: String
            let n: String?
            let e: String?
        }

        let keys: [Key]
    }

    private struct Header: Decodable {
        let alg: String
        let kid: String?
    }

    private struct Claims: Decodable {
        enum Audience: Decodable {
            case one(String)
            case many([String])

            init(from decoder: any Decoder) throws {
                let value = try decoder.singleValueContainer()
                self = try (try? value.decode(String.self)).map(Self.one) ?? .many(value.decode([String].self))
            }

            func includes(_ name: String) -> Bool {
                switch self {
                case let .one(one): one == name
                case let .many(many): many.contains(name)
                }
            }
        }

        let iss: String
        let aud: Audience
        let sub: String
        let exp: Double
        let nonce: String?
        let email: String?
    }

    private static let clockSkew: TimeInterval = 60

    let subject: String
    let email: String?

    init?(_ token: String, keys: Keys, issuer: String, clientID: String, nonce: String, now: Date) {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let header = Self.decode(Header.self, parts[0]), header.alg == "RS256",
              let signature = Data(base64URL: parts[2]),
              let key = keys.keys.first(where: { $0.kty == "RSA" && $0.kid == header.kid }).flatMap(Self.key),
              SecKeyVerifySignature(
                  key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData, signature as CFData, nil
              ),
              let claims = Self.decode(Claims.self, parts[1]), claims.iss == issuer, claims.aud.includes(clientID), claims.nonce == nonce,
              claims.exp > now.timeIntervalSince1970 - Self.clockSkew, !claims.sub.isEmpty
        else { return nil }
        subject = claims.sub
        email = claims.email
    }

    private static func decode<Value: Decodable>(_: Value.Type, _ part: Substring) -> Value? {
        Data(base64URL: part).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private static func key(_ key: Keys.Key) -> SecKey? {
        guard let n = key.n.flatMap({ Data(base64URL: $0) }), let e = key.e.flatMap({ Data(base64URL: $0) }), n.count >= 256 else { return nil }
        let data = item(0x30, item(0x02, positive(n)) + item(0x02, positive(e)))
        let kind = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        return SecKeyCreateWithData(data as CFData, kind as CFDictionary, nil)
    }

    private static func positive(_ number: Data) -> Data {
        (number.first ?? 0) & 0x80 == 0 ? number : Data([0]) + number
    }

    private static func item(_ tag: UInt8, _ content: Data) -> Data {
        var size: [UInt8] = []
        var left = content.count
        while left > 0 {
            size.insert(UInt8(left & 0xFF), at: 0)
            left >>= 8
        }
        let length = content.count < 0x80 ? [UInt8(content.count)] : [0x80 | UInt8(size.count)] + size
        return Data([tag] + length) + content
    }
}
