#if DEBUG && targetEnvironment(simulator)
import CryptoKit
import EhkiCore
import EhkiKeyboard
import EhkiLibrary
import EhkiSync
import EhkiTranslation
import Foundation

@MainActor
enum Demo {
    private static let wanted = ProcessInfo.processInfo.arguments.reduce(into: [String: String]()) { found, argument in
        let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
        if parts.count == 2, parts[0].hasPrefix("EHKI_") { found[parts[0]] = parts[1] }
    }

    static func model() -> AppModel? {
        guard let screen = wanted["EHKI_DEMO"] else { return nil }
        let root = URL.temporaryDirectory.appending(path: "demo-\(UUID().uuidString)", directoryHint: .isDirectory)
        let suite = "ehki.demo"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(wanted["EHKI_LANGUAGE"] ?? "ar", forKey: "interfaceLanguage")
        defaults.set(wanted["EHKI_THEME"] ?? "sand", forKey: "theme")
        defaults.set(wanted["EHKI_LOOK"] ?? "light", forKey: "lightOrDark")
        let isFirst = screen.hasPrefix("first")
        defaults.set(!isFirst, forKey: "finishedSetup")
        defaults.set(screen != "first-look", forKey: "choseLook")
        defaults.set(screen != "first-icloud", forKey: "answeredICloud")
        if screen == "first-language" { defaults.removeObject(forKey: "interfaceLanguage") }
        let key = SymmetricKey(size: .bits256)
        let items = invented()
        var place = PhonePlace()
        place.folder = root
        place.defaults = defaults
        place.openLibrary = {
            let library = try EncryptedLibrary(folder: root.appending(path: "Library"), key: key)
            return Filled(library: library, items: screen == "empty" ? [] : items)
        }
        place.setLibraryAside = {}
        place.canListen = { screen == "first-microphone" ? nil : true }
        place.hasKeyboard = { !isFirst }
        if let server = wanted["EHKI_OPENAI"] {
            place.chatGPT = ChatGPTAddresses(issuer: server, api: server + "/v1")
            place.signInSecret = KeychainSecret(service: "io.github.obadasemary.ehki.demo", label: "Ehki demo sign-in")
        } else {
            place.chatGPT = .nowhere
            place.signInSecret = MemorySecret()
        }
        place.iCloud = ICloudParts(cloud: FakeCloud(FakeICloud(), account: .ready("demo")), keys: FakeSharedKeys(), sharesKeychain: { true })
        if let cohere = wanted["EHKI_COHERE"] { DemoCohere.fill(&place, cohere) }
        let model = AppModel(place: place)
        if wanted["EHKI_COHERE"] == "chosen" { model.settings.listener = .cohere }
        if let wanted = wanted["EHKI_COHERE"], DemoCohere.running.contains(wanted) { model.cohereDownload?.start() }
        model.words.words = [
            Word(written: "deploy", heard: ["ديبلوي"]), Word(written: "staging", heard: ["ستيجنج"]), Word(written: "سارة", heard: ["صارة"]),
        ]
        switch screen {
        case "history": model.navigation.go(to: .history)
        case "numbers": model.navigation.go(to: .numbers)
        case "words": model.navigation.go(to: .words)
        case "settings", "icloud": model.navigation.go(to: .settings)
        case "fix": model.navigation.fix(items[0])
        case "help": model.navigation.isShowingKeyboardHelp = true
        case "first-keyboard": model.firstRun.show(.keyboard)
        case "first-practice": model.firstRun.show(.practice)
        default: break
        }
        if screen == "icloud" { Task { await model.iCloud?.turnOn([.shared, .history]) } }
        return model
    }

    private static func invented() -> [Dictation] {
        let said: [(String, String)] = [
            ("صباح الخير، هبعتلك الـ report قبل الضهر.", "صباح الخير هبعتلك الريبورت قبل الضهر"), ("اعمل merge للـ branch بعد الـ review.", "اعمل ميرج للبرانش بعد الريفيو"),
            ("Please move the meeting to five thirty.", "please move the meeting to five thirty"), ("محتاجين نجيب عيش ولبن وإحنا راجعين.", "محتاجين نجيب عيش ولبن واحنا راجعين"),
            ("الـ build نجح، وهجرب الـ app على الموبايل.", "البيلد نجح وهجرب الاب على الموبايل"),
        ]
        let start = Calendar.current.startOfDay(for: .now)
        let sinceStart = Date.now.timeIntervalSince(start)
        var found: [Dictation] = []
        for day in 0..<40 where day != 6 && day != 13 {
            for turn in 0..<(2 + day % 3) {
                let (text, heard) = said[(day + turn) % said.count]
                let hour = Double(9 + turn * 3) * 3_600
                let date = day == 0 ? start + sinceStart * (0.9 - 0.2 * Double(turn)) : start - Double(day) * 86_400 + hour
                found.append(
                    Dictation(date: date, text: text, heard: heard, appName: nil, appBundleID: nil, listener: .tinyASR, speakingTime: 3.2, waitingTime: 0.4)
                )
            }
        }
        return found.sorted { $0.date > $1.date }
    }
}

private actor Filled: DictationLibrary {
    private let library: EncryptedLibrary
    private var items: [Dictation]

    init(library: EncryptedLibrary, items: [Dictation]) {
        self.library = library
        self.items = items
    }

    private func full() async throws -> EncryptedLibrary {
        let wanted = items
        items = []
        if !wanted.isEmpty { try await library.keep(wanted) }
        return library
    }

    func add(_ dictation: Dictation) async throws { try await full().add(dictation) }
    func update(_ dictation: Dictation) async throws { try await full().update(dictation) }
    func keep(_ dictations: [Dictation]) async throws { try await full().keep(dictations) }
    func delete(_ ids: Set<Dictation.ID>) async throws { try await full().delete(ids) }
    func deleteAll() async throws { try await full().deleteAll() }
    func dictations(matching search: String, before date: Date?, limit: Int) async throws -> [Dictation] {
        try await full().dictations(matching: search, before: date, limit: limit)
    }
    func wordCount(since date: Date) async throws -> Int { try await full().wordCount(since: date) }
    func tallies() async throws -> [Tally] { try await full().tallies() }
    func apply(_ limit: HistoryLimit) async throws { try await full().apply(limit) }
}
#endif
