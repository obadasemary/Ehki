import EhkiCore
import EhkiKeyboard
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class AppSettings: SharedSettings {
    static let listeners: [Listener] = [.tinyASR]
    static var laterListeners: [Listener] { UIDevice.current.userInterfaceIdiom == .pad ? [.cohere] : [] }

    var listener: Listener { didSet { defaults.set(listener.rawValue, forKey: "appListener") } }
    var keyboardListener: Listener { didSet { defaults.set(keyboardListener.rawValue, forKey: "keyboardListener") } }

    override init(defaults: UserDefaults = .standard) {
        func saved(_ key: String) -> Listener {
            defaults.string(forKey: key).flatMap(Listener.init).flatMap { Self.listeners.contains($0) ? $0 : nil } ?? .tinyASR
        }
        listener = saved("appListener")
        keyboardListener = saved("keyboardListener")
        super.init(defaults: defaults)
    }

    func copyForKeyboard(words: [Word]) -> KeyboardCopy {
        var copy = KeyboardCopy()
        copy.words = words
        copy.packs = packs
        copy.writesEnglish = writesEnglish
        copy.language = language
        copy.listener = keyboardListener
        copy.interfaceLanguage = interfaceLanguage == .system ? nil : interfaceLanguage.rawValue
        copy.theme = theme.rawValue
        copy.keepsHistory = historyLimit != .off
        return copy
    }
}
