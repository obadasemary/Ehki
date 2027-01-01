import AppKit
import EhkiCore
import EhkiLibrary
import Observation

enum HoldKeyChoice: String, CaseIterable {
    case rightOption
    case rightCommand
    case rightControl
    case function

    var keyCode: Int64 {
        switch self {
        case .rightOption: 61
        case .rightCommand: 54
        case .rightControl: 62
        case .function: 63
        }
    }

    var flag: UInt64 {
        switch self {
        case .rightOption: 0x40
        case .rightCommand: 0x10
        case .rightControl: 0x2000
        case .function: CGEventFlags.maskSecondaryFn.rawValue
        }
    }

    var family: CGEventFlags {
        switch self {
        case .rightOption: .maskAlternate
        case .rightCommand: .maskCommand
        case .rightControl: .maskControl
        case .function: .maskSecondaryFn
        }
    }

    var title: String { TextDirection.isolated(name) }

    private var name: String {
        switch self {
        case .rightOption: String(localized: "Right Option ⌥")
        case .rightCommand: String(localized: "Right Command ⌘")
        case .rightControl: String(localized: "Right Control ⌃")
        case .function: String(localized: "Fn 🌐")
        }
    }
}

enum InterfaceLanguage: String, CaseIterable {
    case system
    case arabic = "ar"
    case english = "en"
}

@MainActor
@Observable
final class AppSettings {
    private let defaults: UserDefaults

    var listener: Listener { didSet { defaults.set(listener.rawValue, forKey: "listener") } }
    var language: SpokenLanguage { didSet { defaults.set(language.rawValue, forKey: "language") } }
    var holdKey: HoldKeyChoice { didSet { defaults.set(holdKey.rawValue, forKey: "holdKey") } }
    var microphone: String? { didSet { defaults.set(microphone, forKey: "microphone") } }
    private(set) var packs: Set<WordPack.ID>
    var historyLimit: HistoryLimit { didSet { defaults.set(historyLimit.rawValue, forKey: "historyLimit") } }
    var keepsQwenCleoLoaded: Bool { didSet { defaults.set(keepsQwenCleoLoaded, forKey: "keepsQwenCleoLoaded") } }
    var interfaceLanguage: InterfaceLanguage {
        didSet {
            defaults.set(interfaceLanguage.rawValue, forKey: "interfaceLanguage")
            if interfaceLanguage == .system {
                defaults.removeObject(forKey: "AppleLanguages")
            } else {
                defaults.set([interfaceLanguage.rawValue], forKey: "AppleLanguages")
            }
        }
    }
    var finishedSetup: Bool { didSet { defaults.set(finishedSetup, forKey: "finishedSetup") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        listener = defaults.string(forKey: "listener").flatMap(Listener.init) ?? .tinyASR
        language = defaults.string(forKey: "language").flatMap(SpokenLanguage.init) ?? .automatic
        holdKey = defaults.string(forKey: "holdKey").flatMap(HoldKeyChoice.init) ?? .rightOption
        microphone = defaults.string(forKey: "microphone")
        let switches = defaults.dictionary(forKey: "wordPacks") as? [String: Bool] ?? [:]
        let usedBuiltInWords = defaults.object(forKey: "usesBuiltInWords") as? Bool ?? true
        packs = Set(WordPack.all.filter { switches[$0.id.rawValue] ?? ($0.startsOn && usedBuiltInWords) }.map(\.id))
        historyLimit = defaults.string(forKey: "historyLimit").flatMap(HistoryLimit.init) ?? .forever
        keepsQwenCleoLoaded = defaults.bool(forKey: "keepsQwenCleoLoaded")
        interfaceLanguage = defaults.string(forKey: "interfaceLanguage").flatMap(InterfaceLanguage.init) ?? .system
        finishedSetup = defaults.bool(forKey: "finishedSetup")
    }

    func set(_ pack: WordPack.ID, on: Bool) {
        if on { packs.insert(pack) } else { packs.remove(pack) }
        var switches = defaults.dictionary(forKey: "wordPacks") as? [String: Bool] ?? [:]
        switches[pack.rawValue] = on
        defaults.set(switches, forKey: "wordPacks")
    }
}
