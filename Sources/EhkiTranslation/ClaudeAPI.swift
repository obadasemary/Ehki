import EhkiCore
import Foundation

extension TranslationAPI {
    public static let claudeKeys = URL(string: "https://platform.claude.com/settings/keys")!
    public static let claudeUsage = URL(string: "https://platform.claude.com/usage")!

    public static func claude(_ address: String = "https://api.anthropic.com/v1") -> TranslationAPI {
        TranslationAPI(
            secretService: "io.github.obadasemary.ehki.claude", secretLabel: "Ehki Claude API key",
            headers: { ["x-api-key": $0, "anthropic-version": "2026-10-21"] },
            modelsURL: URL(string: address + "/models?limit=1000")!, models: ClaudeAPI.models,
            translateURL: URL(string: address + "/messages")!, question: ClaudeAPI.question, answer: ClaudeAPI.answer, problem: ClaudeAPI.problem
        )
    }
}

private enum ClaudeAPI {
    struct ModelList: Decodable {
        struct Support: Decodable { let supported: Bool }

        struct Capabilities: Decodable {
            let effort: [String: Support]

            private enum CodingKeys: CodingKey { case effort }
            private struct Level: CodingKey {
                let stringValue: String
                var intValue: Int? { nil }
                init(stringValue: String) { self.stringValue = stringValue }
                init?(intValue _: Int) { nil }
            }

            init(from decoder: any Decoder) throws {
                let levels = try decoder.container(keyedBy: CodingKeys.self).nestedContainer(keyedBy: Level.self, forKey: .effort)
                effort = Dictionary(uniqueKeysWithValues: levels.allKeys.compactMap { level in
                    (try? levels.decode(Support.self, forKey: level)).map { (level.stringValue, $0) }
                })
            }
        }

        struct Model: Decodable {
            let id: String
            let display_name: String?
            let capabilities: Capabilities?

            private enum CodingKeys: CodingKey { case id, display_name, capabilities }

            init(from decoder: any Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                id = try values.decode(String.self, forKey: .id)
                display_name = try? values.decode(String.self, forKey: .display_name)
                capabilities = try? values.decode(Capabilities.self, forKey: .capabilities)
            }
        }

        let data: [Model]
    }

    struct Question: Encodable {
        struct Message: Encodable {
            let role = "user"
            let content: String
        }

        struct Output: Encodable { let effort: String }

        let model: String
        let max_tokens = 16_000
        let system: String
        let messages: [Message]
        let output_config: Output?
    }

    struct Answer: Decodable {
        struct Block: Decodable {
            let type: String
            let text: String?
        }

        let stop_reason: String?
        let content: [Block]
    }

    private static let fastestFirst = ["haiku", "sonnet", "opus"]

    static func models(_ data: Data) throws -> [TranslationModel] {
        guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else { throw TranslationProblem.failed }
        func place(_ model: ModelList.Model) -> Int { fastestFirst.firstIndex { model.id.contains($0) } ?? fastestFirst.count }
        let ordered = list.data.enumerated().sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }
        return ordered.map { _, model in
            let efforts = model.capabilities?.effort ?? [:]
            return TranslationModel(
                id: model.id, name: model.display_name ?? model.id,
                efforts: TranslationEffort.allCases.filter { efforts[$0.rawValue]?.supported == true }
            )
        }
    }

    static func question(_ instructions: String, _ text: String, _ model: TranslationModel) throws -> Data {
        try JSONEncoder().encode(Question(
            model: model.id, system: instructions, messages: [.init(content: text)],
            output_config: model.effort.map { .init(effort: $0.rawValue) }
        ))
    }

    static func answer(_ data: Data) throws -> String {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw TranslationProblem.failed }
        switch answer.stop_reason {
        case "end_turn", "stop_sequence": return answer.content.filter { $0.type == "text" }.compactMap(\.text).joined()
        case "refusal": throw TranslationProblem.notAllowed
        default: throw TranslationProblem.failed
        }
    }

    static func problem(_ status: Int, _ data: Data) -> TranslationProblem {
        switch status {
        case 401: .signedOut
        case 402, 429: .overLimit
        case 403: .notAllowed
        case 400 where String(decoding: data, as: UTF8.self).localizedCaseInsensitiveContains("credit balance"): .overLimit
        default: .failed
        }
    }
}
