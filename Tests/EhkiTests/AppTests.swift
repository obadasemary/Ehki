@testable import Ehki
import EhkiCore
import EhkiLibrary
import Foundation
import Testing

private actor SilentMicrophone: Recording {
    private(set) var starts = 0
    private(set) var stops = 0
    func start() { starts += 1 }
    func stop() -> [Float] {
        stops += 1
        return []
    }
}

@MainActor
final class AppTests {
    private var suites: [String] = []

    isolated deinit {
        for name in suites {
            UserDefaults.standard.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(name).plist"))
        }
    }

    private func defaults() -> UserDefaults {
        let name = "ehki.tests.\(UUID().uuidString)"
        suites.append(name)
        return UserDefaults(suiteName: name)!
    }

    private func place(_ library: MemoryLibrary, _ defaults: UserDefaults, _ folder: URL) -> Place {
        let microphone = SilentMicrophone()
        return Place(
            folder: folder, defaults: defaults, listensToKeys: false, openLibrary: { library }, setLibraryAside: {}, canListen: { false },
            canType: { false }, microphones: { [] }, defaultMicrophone: { nil }, makeRecorder: { _, _ in microphone },
            makeMeter: { _, _ in microphone }
        )
    }

    @Test func packsStartAsDesigned() {
        #expect(AppSettings(defaults: defaults()).packs == [.developer, .work])
    }

    @Test func builtInWordsTurnedOffBeforeStayOff() {
        let defaults = defaults()
        defaults.set(false, forKey: "usesBuiltInWords")
        #expect(AppSettings(defaults: defaults).packs.isEmpty)
    }

    @Test func aPackSwitchIsRemembered() {
        let defaults = defaults()
        let settings = AppSettings(defaults: defaults)
        settings.set(.design, on: true)
        settings.set(.developer, on: false)
        #expect(AppSettings(defaults: defaults).packs == [.design, .work])
    }

    @Test func aFixedWordComesOutRightFromTheApp() throws {
        let folder = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(place: place(MemoryLibrary(), defaults(), folder))
        #expect(model.currentCleanup().clean("بص على الستيجنج") == "بص على الستيجنج")
        model.remember("staging", heard: ["ستيجنج"])
        #expect(model.currentCleanup().clean("بص على الستيجنج") == "بص على الـ staging")
        let again = AppModel(place: place(MemoryLibrary(), defaults(), folder))
        #expect(again.words.words.map(\.written) == ["staging"])
        model.settings.set(.design, on: true)
        #expect(model.currentCleanup().clean("البادينج كبير") == "الـ padding كبير")
    }

    @Test func aDamagedWordsFileIsKeptAside() throws {
        let folder = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "words.json")
        try Data("not json".utf8).write(to: file)
        let store = WordStore(file: file)
        #expect(store.wasDamaged && store.words.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.appendingPathExtension("damaged").path))
    }

    @Test func theMicrophoneIsOnOnlyWhileTesting() async {
        let microphone = SilentMicrophone()
        let check = MicrophoneCheck { _, _ in microphone }
        let listening = Task { await check.listen(to: nil) }
        while check.state != .on { await Task.yield() }
        #expect(await microphone.stops == 0)
        listening.cancel()
        await listening.value
        #expect(check.state == .off)
        #expect(await microphone.stops == 1)
    }
}
