import Foundation
import Synchronization

enum AppLanguage {
    private struct Chosen {
        var code = Bundle.main.preferredLocalizations.first ?? "en"
        var bundle = Bundle.main
        var locale = Locale.current

        init(_ code: String?) {
            if let code, let path = Bundle.main.path(forResource: code, ofType: "lproj"), let found = Bundle(path: path) {
                self.code = code
                bundle = found
            }
            var parts = Locale.Components(locale: .current)
            parts.languageComponents = Locale.Language.Components(identifier: self.code)
            parts.numberingSystem = Locale.NumberingSystem("latn")
            locale = Locale(components: parts)
        }
    }

    private static let chosen = Mutex(Chosen(nil))

    static func use(_ language: InterfaceLanguage) {
        let new = Chosen(language == .system ? nil : language.rawValue)
        chosen.withLock { $0 = new }
    }

    static var code: String { chosen.withLock { $0.code } }
    static var bundle: Bundle { chosen.withLock { $0.bundle } }
    static var locale: Locale { chosen.withLock { $0.locale } }
    static var isArabic: Bool { code == "ar" }
}
