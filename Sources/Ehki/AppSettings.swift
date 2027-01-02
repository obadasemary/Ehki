import EhkiCore
import Foundation
import Observation

@MainActor
@Observable
final class AppSettings: SharedSettings {
    let edgeMark: EdgeMarkChoice

    var listener: Listener { didSet { defaults.set(listener.rawValue, forKey: "listener") } }
    var speakingKeys: [SpeakingKeys] { didSet { defaults.set(try? JSONEncoder().encode(speakingKeys), forKey: "speakingKeys") } }
    var microphone: String? { didSet { defaults.set(microphone, forKey: "microphone") } }
    var keepsQwenCleoLoaded: Bool { didSet { defaults.set(keepsQwenCleoLoaded, forKey: "keepsQwenCleoLoaded") } }
    var keepsCohereLoaded: Bool { didSet { defaults.set(keepsCohereLoaded, forKey: "keepsCohereLoaded") } }
    var hidesFromDock: Bool { didSet { defaults.set(hidesFromDock, forKey: "hidesFromDock") } }

    override init(defaults: UserDefaults = .standard) {
        edgeMark = EdgeMarkChoice(defaults: defaults)
        listener = defaults.string(forKey: "listener").flatMap(Listener.init) ?? .tinyASR
        let saved = defaults.data(forKey: "speakingKeys").flatMap { try? JSONDecoder().decode([SpeakingKeys].self, from: $0) } ?? []
        speakingKeys = saved.isEmpty ? Self.olderKeys(in: defaults) : saved
        microphone = defaults.string(forKey: "microphone")
        keepsQwenCleoLoaded = defaults.bool(forKey: "keepsQwenCleoLoaded")
        keepsCohereLoaded = defaults.bool(forKey: "keepsCohereLoaded")
        hidesFromDock = defaults.bool(forKey: "hidesFromDock")
        super.init(defaults: defaults)
    }

    private static func olderKeys(in defaults: UserDefaults) -> [SpeakingKeys] {
        let style = defaults.string(forKey: "keyStyle").flatMap(HoldKey.Style.init) ?? .hold
        let several = (defaults.stringArray(forKey: "holdKeys") ?? []).compactMap(ModifierKey.init)
        let single = defaults.string(forKey: "holdKey").flatMap(ModifierKey.init) ?? .rightOption
        let keys = !several.isEmpty ? several : single == .rightOption ? [.rightOption, .leftOption] : [single]
        return keys.map { SpeakingKeys([$0], style: style) }
    }
}
