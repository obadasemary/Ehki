import Foundation

enum InterfaceLanguage: String, CaseIterable {
    case system
    case arabic = "ar"
    case german = "de"
    case english = "en"
    case spanish = "es"
    case french = "fr"
    case portuguese = "pt-BR"
    case turkish = "tr"
    case chinese = "zh-Hans"
    case japanese = "ja"

    static let shipped = allCases.filter { $0 != .system }

    var ownName: String {
        switch self {
        case .system: ""
        case .arabic: "العربية"
        case .german: "Deutsch"
        case .english: "English"
        case .spanish: "Español"
        case .french: "Français"
        case .portuguese: "Português (Brasil)"
        case .turkish: "Türkçe"
        case .chinese: "简体中文"
        case .japanese: "日本語"
        }
    }

    static func forgetRemoved(in defaults: UserDefaults) {
        guard let saved = defaults.string(forKey: "interfaceLanguage"), Self(rawValue: saved) == nil else { return }
        defaults.removeObject(forKey: "interfaceLanguage")
        if defaults.stringArray(forKey: "AppleLanguages") == [saved] { defaults.removeObject(forKey: "AppleLanguages") }
    }
}
