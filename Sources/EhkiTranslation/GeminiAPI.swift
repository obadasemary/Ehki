import EhkiCore
import Foundation

extension TranslationAPI {
    public static let geminiKeys = URL(string: "https://aistudio.google.com/api-keys")!
    public static let geminiUsage = URL(string: "https://aistudio.google.com/usage")!

    public static func gemini(_ address: String = "https://generativelanguage.googleapis.com/v1beta") -> TranslationAPI {
        TranslationAPI(
            secretService: "io.github.obadasemary.ehki.gemini", secretLabel: "Ehki Gemini API key",
            headers: { ["x-goog-api-key": $0, "Api-Revision": "2026-05-20"] },
            modelsURL: URL(string: address + "/models?pageSize=1000")!, models: GeminiAPI.models,
            translateURL: URL(string: address + "/interactions")!, question: GeminiAPI.question, answer: GeminiAPI.answer, problem: GeminiAPI.problem
        )
    }
}

private enum GeminiAPI {
    struct ModelList: Decodable {
        struct Model: Decodable {
            let name: String
            let displayName: String?
            let supportedGenerationMethods: [String]?
        }

        let models: [Model]
    }

    struct Question: Encodable {
        struct Thinking: Encodable { let thinking_level: String }

        let model: String
        let system_instruction: String
        let input: String
        let store = false
        let generation_config: Thinking?
    }

    struct Answer: Decodable {
        struct Step: Decodable {
            struct Part: Decodable {
                let type: String?
                let text: String?
            }

            let type: String
            let content: [Part]?

            private enum CodingKeys: CodingKey { case type, content }

            init(from decoder: any Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                type = try values.decode(String.self, forKey: .type)
                content = try? values.decode([Part].self, forKey: .content)
            }
        }

        let status: String
        let steps: [Step]?
    }

    private static let levels: [(id: String, efforts: [TranslationEffort])] = [
        ("gemini-helium", [.minimal, .low, .medium, .high, .xhigh]),
        ("gemini-3.5-flash-lite", [.minimal, .low, .medium, .high]),
        ("gemini-3.1-flash-lite", [.minimal, .low, .medium, .high]),
        ("gemini-3.8-flash", [.low, .medium, .high]),
        ("gemini-3.6-flash", [.minimal, .low, .medium, .high]),
        ("gemini-3-flash-preview", [.minimal, .low, .medium, .high]),
        ("gemini-4-hydrogen", [.low, .medium, .high, .xhigh]),
        ("gemini-4-carbon", [.low, .medium, .high]),
        ("gemini-4-neon", [.low, .medium, .high, .xhigh]),
        ("gemini-3.1-pro-preview", [.low, .medium, .high]),
        ("gemini-3-pro-preview", [.low, .high]),
    ]
    private static let notForText = ["image", "tts", "audio", "live", "embedding", "robotics", "computer-use", "veo", "omni", "research"]

    static func models(_ data: Data) throws -> [TranslationModel] {
        guard let list = try? JSONDecoder().decode(ModelList.self, from: data) else { throw TranslationProblem.failed }
        let offered = list.models.compactMap { model -> (id: String, name: String)? in
            let id = model.name.replacingOccurrences(of: "models/", with: "")
            guard id.hasPrefix("gemini-"), model.supportedGenerationMethods?.contains("generateContent") == true,
                  !notForText.contains(where: id.contains)
            else { return nil }
            return (id, model.displayName ?? id)
        }
        let known = levels.compactMap { level in
            offered.first { $0.id == level.id }.map { TranslationModel(id: $0.id, name: $0.name, efforts: level.efforts) }
        }
        let others = offered.filter { model in !levels.contains { $0.id == model.id } }.map { TranslationModel(id: $0.id, name: $0.name) }
        return known + others
    }

    static func question(_ instructions: String, _ text: String, _ model: TranslationModel) throws -> Data {
        try JSONEncoder().encode(Question(
            model: model.id, system_instruction: instructions, input: text,
            generation_config: model.effort.map { .init(thinking_level: $0.rawValue) }
        ))
    }

    static func answer(_ data: Data) throws -> String {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data), answer.status == "completed",
              let last = answer.steps?.last(where: { $0.type == "model_output" })
        else { throw TranslationProblem.failed }
        return (last.content ?? []).filter { $0.type == "text" || $0.type == nil }.compactMap(\.text).joined()
    }

    static func problem(_ status: Int, _ data: Data) -> TranslationProblem {
        let text = String(decoding: data, as: UTF8.self)
        return switch status {
        case 400 where text.contains("API_KEY_INVALID") || text.localizedCaseInsensitiveContains("API key not valid"): .signedOut
        case 401: .signedOut
        case 402, 429: .overLimit
        case 403: .notAllowed
        default: .failed
        }
    }
}
