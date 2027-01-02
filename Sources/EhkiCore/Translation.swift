import Foundation

public enum TranslationProblem: String, Error, CaseIterable, Sendable {
    case offline
    case signedOut
    case overLimit
    case tooSlow
    case notAllowed
    case failed
    case passwordField
    case missingNumber
}

public protocol Translating: Sendable {
    func extraTime(for text: String) -> Duration
    func prepare() async
    func translate(_ text: String) async throws -> String
}

extension Translating {
    public func extraTime(for _: String) -> Duration { .zero }
}

public enum TranslatorID: String, CaseIterable, Identifiable, Sendable {
    case chatGPT
    case gemma
    case claudeCode
    case claudeKey
    case antigravity
    case geminiKey

    public var id: Self { self }

    public var name: String {
        switch self {
        case .chatGPT: "ChatGPT"
        case .gemma: "Gemma 4"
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
    func extraTime(for text: String) -> Duration
    func account() async throws -> String?
    func disconnect() async throws -> Bool
    func prepare() async
    func stop() async
    func models() async throws -> [TranslationModel]
    func translate(_ text: String, with model: TranslationModel) async throws -> String
}

extension TranslationService {
    public func stop() async {}
    public func extraTime(for _: String) -> Duration { .zero }
}

public protocol BrowserTranslationService: TranslationService {
    func connect(asAnother: Bool, page: CallbackPage, open: @escaping @Sendable (URL) async -> Void) async throws -> String
    func cameBack() async
}

extension BrowserTranslationService {
    public func cameBack() async {}
}

public protocol KeyTranslationService: TranslationService {
    func connect(key: String) async throws -> String
}

public protocol ProgramTranslationService: TranslationService {
    func connect() async throws -> String
}

public protocol DownloadedTranslationService: TranslationService {
    var spaceNeeded: Int64 { get }
    func downloadedPart() async -> Double
    func install(progress: @escaping @Sendable (Double) -> Void) async throws -> String
    func updatePart() async -> Double?
    func update(progress: @escaping @Sendable (Double) -> Void) async throws
}

public enum TranslationWay: Sendable {
    case browser(any BrowserTranslationService)
    case key(any KeyTranslationService)
    case program(any ProgramTranslationService)
    case download(any DownloadedTranslationService)

    public var service: any TranslationService {
        switch self {
        case let .browser(service): service
        case let .key(service): service
        case let .program(service): service
        case let .download(service): service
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

    public static func keepsNumbers(of original: String, in english: String) -> Bool {
        let answer = plainDigits(english)
        let found = Set(answer.matches(of: /[0-9]+/).compactMap { Int($0.output) })
        let words = Set(english.lowercased().split { !$0.isLetter }.map(String.init))
        return plainDigits(original).matches(of: /([0-9]+)(?:\.([0-9]+))?(?:\s*([\p{Arabic}]+))?/).allSatisfy { match in
            let (_, whole, part, next) = match.output
            guard let number = Int(whole) else { return answer.contains(whole) }
            if found.contains(number), part.map({ Int($0).map(found.contains) ?? true }) ?? true { return true }
            if let scale = next.flatMap({ scales[String($0)] }), let value = Double("\(whole).\(part ?? "0")"),
               found.contains(Int((value * scale).rounded())) { return true }
            if let next, ["الا", "إلا"].contains(String(next)), found.contains(number == 1 ? 12 : number - 1) { return true }
            return part == nil && smallNumbers.indices.contains(number) && !words.isDisjoint(with: smallNumbers[number])
        }
    }

    private static let scales: [String: Double] = [
        "الف": 1000, "ألف": 1000, "الاف": 1000, "آلاف": 1000, "تلاف": 1000, "مليون": 1_000_000, "ملايين": 1_000_000, "مليار": 1_000_000_000,
    ]

    private static let smallNumbers: [Set<String>] = [
        ["zero", "no"], ["one", "first", "once", "single"], ["two", "second", "twice"], ["three", "third"], ["four", "fourth"], ["five", "fifth"],
        ["six", "sixth"], ["seven", "seventh"], ["eight", "eighth"], ["nine", "ninth"], ["ten", "tenth"], ["eleven", "eleventh"],
        ["twelve", "twelfth", "noon", "midnight"],
    ]

    private static func plainDigits(_ text: String) -> String {
        String(text.map { $0.wholeNumberValue.flatMap { $0 < 10 ? Character(String($0)) : nil } ?? $0 })
            .replacing(/([0-9])[,٬](?=[0-9]{3}(?![0-9]))/) { $0.output.1 }.replacing("٫", with: ".")
    }

    public static func allowance(for text: String) -> Duration {
        .seconds(10) + .milliseconds(5 * text.count)
    }
}
