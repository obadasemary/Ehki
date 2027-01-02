import AppKit
import EhkiCore
import EhkiLibrary
import EhkiSync
import Observation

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

@MainActor
@Observable
final class AppSettings {
    private let defaults: UserDefaults
    let edgeMark: EdgeMarkChoice
    @ObservationIgnored var onShare: ((String, SharedValue) -> Void)?
    @ObservationIgnored private var isTaking = false

    var listener: Listener { didSet { defaults.set(listener.rawValue, forKey: "listener") } }
    var language: SpokenLanguage { didSet { keep("language", .text(language.rawValue)) } }
    var speakingKeys: [SpeakingKeys] { didSet { defaults.set(try? JSONEncoder().encode(speakingKeys), forKey: "speakingKeys") } }
    var microphone: String? { didSet { defaults.set(microphone, forKey: "microphone") } }
    private(set) var packs: Set<WordPack.ID>
    var writesEnglish: Bool { didSet { keep("writesEnglish", .yes(writesEnglish)) } }
    var historyLimit: HistoryLimit { didSet { defaults.set(historyLimit.rawValue, forKey: "historyLimit") } }
    var typingSpeed: Int { didSet { keep("typingSpeed", .number(typingSpeed)) } }
    var keepsQwenCleoLoaded: Bool { didSet { defaults.set(keepsQwenCleoLoaded, forKey: "keepsQwenCleoLoaded") } }
    var keepsCohereLoaded: Bool { didSet { defaults.set(keepsCohereLoaded, forKey: "keepsCohereLoaded") } }
    var interfaceLanguage: InterfaceLanguage {
        didSet {
            choseLanguage = true
            defaults.set(interfaceLanguage.rawValue, forKey: "interfaceLanguage")
            if interfaceLanguage == .system {
                defaults.removeObject(forKey: "AppleLanguages")
            } else {
                defaults.set([interfaceLanguage.rawValue], forKey: "AppleLanguages")
            }
        }
    }
    private(set) var choseLanguage: Bool
    var theme: ThemeName { didSet { keep("theme", .text(theme.rawValue)) } }
    var lightOrDark: LightOrDark { didSet { keep("lightOrDark", .text(lightOrDark.rawValue)) } }
    var choseLook: Bool { didSet { defaults.set(choseLook, forKey: "choseLook") } }
    var answeredICloud: Bool { didSet { defaults.set(answeredICloud, forKey: "answeredICloud") } }
    var numbersPeriod: Numbers.Period { didSet { defaults.set(numbersPeriod.rawValue, forKey: "numbersPeriod") } }
    var hidesFromDock: Bool { didSet { defaults.set(hidesFromDock, forKey: "hidesFromDock") } }
    var finishedSetup: Bool { didSet { defaults.set(finishedSetup, forKey: "finishedSetup") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        edgeMark = EdgeMarkChoice(defaults: defaults)
        listener = defaults.string(forKey: "listener").flatMap(Listener.init) ?? .tinyASR
        language = defaults.string(forKey: "language").flatMap(SpokenLanguage.init) ?? .automatic
        let saved = defaults.data(forKey: "speakingKeys").flatMap { try? JSONDecoder().decode([SpeakingKeys].self, from: $0) } ?? []
        speakingKeys = saved.isEmpty ? Self.olderKeys(in: defaults) : saved
        microphone = defaults.string(forKey: "microphone")
        let switches = defaults.dictionary(forKey: "wordPacks") as? [String: Bool] ?? [:]
        let usedBuiltInWords = defaults.object(forKey: "usesBuiltInWords") as? Bool ?? true
        packs = Set(WordPack.all.filter { switches[$0.id.rawValue] ?? ($0.startsOn && usedBuiltInWords) }.map(\.id))
        writesEnglish = defaults.object(forKey: "writesEnglish") as? Bool ?? true
        historyLimit = defaults.string(forKey: "historyLimit").flatMap(HistoryLimit.init) ?? .forever
        typingSpeed = (defaults.object(forKey: "typingSpeed") as? Int).flatMap { Numbers.typingSpeeds.contains($0) ? $0 : nil } ?? 40
        keepsQwenCleoLoaded = defaults.bool(forKey: "keepsQwenCleoLoaded")
        keepsCohereLoaded = defaults.bool(forKey: "keepsCohereLoaded")
        interfaceLanguage = defaults.string(forKey: "interfaceLanguage").flatMap(InterfaceLanguage.init) ?? .system
        choseLanguage = defaults.string(forKey: "interfaceLanguage") != nil
        theme = defaults.string(forKey: "theme").flatMap(ThemeName.init) ?? .standard
        lightOrDark = defaults.string(forKey: "lightOrDark").flatMap(LightOrDark.init) ?? .light
        choseLook = defaults.bool(forKey: "choseLook")
        answeredICloud = defaults.bool(forKey: "answeredICloud")
        numbersPeriod = defaults.string(forKey: "numbersPeriod").flatMap(Numbers.Period.init) ?? .sevenDays
        hidesFromDock = defaults.bool(forKey: "hidesFromDock")
        finishedSetup = defaults.bool(forKey: "finishedSetup")
    }

    private static func olderKeys(in defaults: UserDefaults) -> [SpeakingKeys] {
        let style = defaults.string(forKey: "keyStyle").flatMap(HoldKey.Style.init) ?? .hold
        let several = (defaults.stringArray(forKey: "holdKeys") ?? []).compactMap(ModifierKey.init)
        let single = defaults.string(forKey: "holdKey").flatMap(ModifierKey.init) ?? .rightOption
        let keys = !several.isEmpty ? several : single == .rightOption ? [.rightOption, .leftOption] : [single]
        return keys.map { SpeakingKeys([$0], style: style) }
    }

    func set(_ pack: WordPack.ID, on: Bool) {
        if on { packs.insert(pack) } else { packs.remove(pack) }
        var switches = defaults.dictionary(forKey: "wordPacks") as? [String: Bool] ?? [:]
        switches[pack.rawValue] = on
        defaults.set(switches, forKey: "wordPacks")
        share(Self.packPrefix + pack.rawValue, .yes(on))
    }

    private static let packPrefix = "pack-"

    private func keep(_ key: String, _ value: SharedValue) {
        switch value {
        case let .text(text): defaults.set(text, forKey: key)
        case let .number(number): defaults.set(number, forKey: key)
        case let .yes(isOn): defaults.set(isOn, forKey: key)
        }
        share(key, value)
    }

    private func share(_ key: String, _ value: SharedValue) {
        if !isTaking { onShare?(key, value) }
    }

    var choseHistoryLimit: Bool { defaults.string(forKey: "historyLimit") != nil }

    var chosen: [String: SharedValue] {
        let all: [String: SharedValue] = [
            "language": .text(language.rawValue), "writesEnglish": .yes(writesEnglish), "typingSpeed": .number(typingSpeed),
            "theme": .text(theme.rawValue), "lightOrDark": .text(lightOrDark.rawValue),
        ]
        let switches = defaults.dictionary(forKey: "wordPacks") as? [String: Bool] ?? [:]
        let packs = switches.map { (Self.packPrefix + $0.key, SharedValue.yes($0.value)) }
        return all.filter { defaults.object(forKey: $0.key) != nil }.merging(packs) { $1 }
    }

    func take(_ shared: [String: SharedValue]) {
        isTaking = true
        defer { isTaking = false }
        for (key, value) in shared where chosen[key] != value {
            switch (key, value) {
            case let ("language", .text(text)): if let found = SpokenLanguage(rawValue: text) { language = found }
            case let ("writesEnglish", .yes(isOn)): writesEnglish = isOn
            case let ("typingSpeed", .number(speed)): if Numbers.typingSpeeds.contains(speed) { typingSpeed = speed }
            case let ("theme", .text(text)): if let found = ThemeName(rawValue: text) { theme = found }
            case let ("lightOrDark", .text(text)): if let found = LightOrDark(rawValue: text) { lightOrDark = found }
            case let (key, .yes(isOn)) where key.hasPrefix(Self.packPrefix):
                let id = String(key.dropFirst(Self.packPrefix.count))
                if let pack = WordPack.all.first(where: { $0.id.rawValue == id }) { set(pack.id, on: isOn) }
            default: break
            }
        }
    }
}
