@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import Testing

@MainActor
final class StoredChoicesTests {
    private let name = "ehki.tests.\(UUID().uuidString)"
    private let folder = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
    private var file: URL { folder.appending(path: "words.json") }
    private let defaults: UserDefaults

    init() throws {
        defaults = UserDefaults(suiteName: name)!
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    isolated deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(name).plist"))
    }

    private func copies() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent != "words.json" }.map { try String(contentsOf: $0, encoding: .utf8) })
    }

    @Test func theNumbersOpenOnThePeriodChosenLast() {
        #expect(AppSettings(defaults: defaults).numbersPeriod == .sevenDays)
        for period in Numbers.Period.allCases {
            AppSettings(defaults: defaults).numbersPeriod = period
            #expect(AppSettings(defaults: defaults).numbersPeriod == period)
        }
    }

    @Test func everyDamagedWordsFileIsKept() throws {
        for text in ["one", "two", "three"] {
            try Data(text.utf8).write(to: file)
            let store = WordStore(file: file)
            #expect(store.wasDamaged)
            store.words = []
        }
        #expect(try copies() == ["one", "two", "three"])
    }

    @Test func theSameDamagedFileIsCopiedOnce() throws {
        try Data("one".utf8).write(to: file)
        for _ in 0..<3 { _ = WordStore(file: file) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }

    @Test func aWordsFileThatCannotBeCopiedIsNotReplaced() throws {
        try Data("precious".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: file.path)
        let store = WordStore(file: file)
        store.words = [Word(written: "deploy", heard: ["ديبلوي"])]
        #expect(store.saveFailed)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        #expect(try String(contentsOf: file, encoding: .utf8) == "precious")
        store.words.append(Word(written: "staging", heard: ["ستيجنج"]))
        #expect(!store.saveFailed)
        #expect(try copies() == ["precious"])
        #expect(WordStore(file: file).words.map(\.written) == ["deploy", "staging"])
    }

    @Test func aMissingWordsFileIsNotDamage() {
        #expect(!WordStore(file: file).wasDamaged)
    }

    @Test func cohereIsRememberedAndNotKeptLoadedUntilAsked() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.listener == .tinyASR)
        #expect(!settings.keepsCohereLoaded)
        settings.listener = .cohere
        settings.keepsCohereLoaded = true
        #expect(AppSettings(defaults: defaults).listener == .cohere)
        #expect(AppSettings(defaults: defaults).keepsCohereLoaded)
    }

    @Test func keepingQwenCleoLoadedIsOffAndRemembered() {
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.keepsQwenCleoLoaded)
        settings.keepsQwenCleoLoaded = true
        #expect(AppSettings(defaults: defaults).keepsQwenCleoLoaded)
    }

    @Test func theTypingSpeedStartsAtFortyAndIsRemembered() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.typingSpeed == 40)
        settings.typingSpeed = 65
        #expect(AppSettings(defaults: defaults).typingSpeed == 65)
        defaults.set(0, forKey: "typingSpeed")
        #expect(AppSettings(defaults: defaults).typingSpeed == 40)
    }

    private var chosenLanguages: [String]? {
        UserDefaults.standard.persistentDomain(forName: name)?["AppleLanguages"] as? [String]
    }

    @Test(arguments: [(nil, [ModifierKey.rightOption, .leftOption]), ("rightOption", [.rightOption, .leftOption]), ("function", [.function])])
    func theOldKeyChoiceIsCarriedOver(old: String?, keys: [ModifierKey]) {
        let suite = "ehki.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(old, forKey: "holdKey")
        #expect(AppSettings(defaults: defaults).speakingKeys == keys.map { SpeakingKeys([$0]) })
        AppSettings(defaults: defaults).speakingKeys = [SpeakingKeys([.rightControl], style: .press)]
        #expect(AppSettings(defaults: defaults).speakingKeys == [SpeakingKeys([.rightControl], style: .press)])
    }

    @Test func recordingKeepsEverythingPressedTogether() {
        var chord = KeyRecording()
        #expect(chord.change([.leftControl]) == nil)
        #expect(chord.change([.leftControl, .leftOption]) == nil)
        #expect(chord.change([.leftOption]) == nil)
        #expect(chord.change([]) == SpeakingKeys([.leftControl, .leftOption], style: .press))
        var space = KeyRecording()
        #expect(space.change([.leftOption]) == nil)
        space.press(49)
        #expect(space.change([]) == nil)
        #expect(space.release(49) == SpeakingKeys([.leftOption], key: 49, style: .press))
    }

    @Test func aLanguageThatWasRemovedFallsBackToTheMac() {
        defaults.set("hi", forKey: "interfaceLanguage")
        defaults.set(["hi"], forKey: "AppleLanguages")
        InterfaceLanguage.forgetRemoved(in: defaults)
        #expect(chosenLanguages == nil)
        #expect(UserDefaults.standard.persistentDomain(forName: name)?["interfaceLanguage"] == nil)
        #expect(AppSettings(defaults: defaults).interfaceLanguage == .system)
    }

    @Test(arguments: [nil, "hi", "de"])
    func aLanguageChosenInSystemSettingsIsKept(saved: String?) {
        defaults.set(saved, forKey: "interfaceLanguage")
        defaults.set(["fr-FR", "en"], forKey: "AppleLanguages")
        InterfaceLanguage.forgetRemoved(in: defaults)
        #expect(chosenLanguages == ["fr-FR", "en"])
    }

    @Test func theInterfaceLanguageIsHandedToMacOS() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.interfaceLanguage == .system)
        #expect(chosenLanguages == nil)
        settings.interfaceLanguage = .arabic
        #expect(chosenLanguages == ["ar"])
        #expect(AppSettings(defaults: defaults).interfaceLanguage == .arabic)
        settings.interfaceLanguage = .english
        #expect(chosenLanguages == ["en"])
        settings.interfaceLanguage = .system
        #expect(chosenLanguages == nil)
        #expect(AppSettings(defaults: defaults).interfaceLanguage == .system)
    }
}
