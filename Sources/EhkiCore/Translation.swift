import Foundation

public enum TranslationProblem: String, Error, CaseIterable, Sendable {
    case offline
    case signedOut
    case overLimit
    case tooSlow
    case notAllowed
    case failed
    case passwordField
}

public protocol Translating: Sendable {
    var extraTime: Duration { get }
    func prepare() async
    func translate(_ text: String) async throws -> String
}

extension Translating {
    public var extraTime: Duration { .zero }
}

public enum TranslatorID: String, CaseIterable, Identifiable, Sendable {
    case chatGPT
    case claudeCode
    case claudeKey
    case antigravity
    case geminiKey

    public var id: Self { self }

    public var name: String {
        switch self {
        case .chatGPT: "ChatGPT"
        case .claudeCode: "Claude Code"
        case .claudeKey: "Claude API"
        case .antigravity: "Antigravity"
        case .geminiKey: "Gemini API"
        }
    }
}

public enum TranslationEffort: String, Codable, CaseIterable, Sendable {
    case none
    case minimal
    case low
    case medium
    case high
    case xhigh
    case max
}

public struct TranslationModel: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let efforts: [TranslationEffort]
    public let effort: TranslationEffort?

    public init(id: String, name: String, efforts: [TranslationEffort] = [], effort: TranslationEffort? = nil) {
        self.id = id
        self.name = name
        self.efforts = efforts
        self.effort = effort ?? efforts.first
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        efforts = (try? values.decode([TranslationEffort].self, forKey: .efforts)) ?? []
        effort = try? values.decode(TranslationEffort.self, forKey: .effort)
    }

    public func thinking(_ wanted: TranslationEffort?) -> TranslationModel {
        guard let wanted, efforts.contains(wanted) else { return self }
        return TranslationModel(id: id, name: name, efforts: efforts, effort: wanted)
    }
}

public protocol TranslationService: Sendable {
    var extraTime: Duration { get }
    func account() async throws -> String?
    func disconnect() async throws -> Bool
    func prepare() async
    func models() async throws -> [TranslationModel]
    func translate(_ text: String, with model: TranslationModel) async throws -> String
}

extension TranslationService {
    public var extraTime: Duration { .zero }
}

public protocol BrowserTranslationService: TranslationService {
    func connect(asAnother: Bool, page: CallbackPage, open: @escaping @Sendable (URL) async -> Void) async throws -> String
}

public protocol KeyTranslationService: TranslationService {
    func connect(key: String) async throws -> String
}

public protocol ProgramTranslationService: TranslationService {
    func connect() async throws -> String
}

public enum TranslationWay: Sendable {
    case browser(any BrowserTranslationService)
    case key(any KeyTranslationService)
    case program(any ProgramTranslationService)

    public var service: any TranslationService {
        switch self {
        case let .browser(service): service
        case let .key(service): service
        case let .program(service): service
        }
    }
}

public struct CallbackPage: Sendable {
    public let title: String
    public let detail: String
    public let isRightToLeft: Bool

    public init(title: String, detail: String, isRightToLeft: Bool = false) {
        self.title = title
        self.detail = detail
        self.isRightToLeft = isRightToLeft
    }
}

public enum TranslationText {
    public static func needsTranslation(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: Script.isArabic)
    }

    public static func accepted(_ answer: String, for original: String) -> String? {
        let kept = answer.unicodeScalars.filter { scalar in
            scalar == "\n" || scalar == "\t" || scalar.properties.generalCategory != .control
        }
        let text = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= original.count * 4 + 80 else { return nil }
        return text
    }

    public static func allowance(for text: String) -> Duration {
        .seconds(10) + .milliseconds(5 * text.count)
    }
}
