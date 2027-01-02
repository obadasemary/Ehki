import Foundation

enum AppLanguage {
    static let code = Bundle.main.preferredLocalizations.first ?? "en"
    static let bundle = Bundle.main
    static let isArabic = code == "ar"

    static let locale: Locale = {
        var parts = Locale.Components(locale: .current)
        parts.languageComponents = Locale.Language.Components(identifier: code)
        parts.numberingSystem = Locale.NumberingSystem("latn")
        return Locale(components: parts)
    }()
}
