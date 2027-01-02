#if DEBUG
import AppKit
import EhkiCore
import EhkiLibrary
import EhkiTranslation
import SwiftUI

actor MemoryLibrary: DictationLibrary {
    private var items: [Dictation]
    private var limit = HistoryLimit.forever

    init(_ items: [Dictation] = []) { self.items = items }

    func add(_ dictation: Dictation) {
        guard limit != .off else { return }
        items.append(dictation)
    }

    func update(_ dictation: Dictation) throws {
        guard let index = items.firstIndex(where: { $0.id == dictation.id }) else { throw LibraryError.notFound }
        items[index] = dictation
    }

    func delete(_ ids: Set<Dictation.ID>) { items.removeAll { ids.contains($0.id) } }
    func deleteAll() { items = [] }
    func apply(_ limit: HistoryLimit) { self.limit = limit }

    func dictations(matching search: String, before date: Date?, limit: Int) -> [Dictation] {
        let wanted = TextRules.folded(search)
        let matches = items.sorted { $0.date > $1.date }.filter { item in
            (wanted.isEmpty || TextRules.folded(item.text + " " + item.heard).contains(wanted)) && date.map { item.date < $0 } ?? true
        }
        return Array(matches.prefix(limit))
    }

    func wordCount(since date: Date) -> Int {
        items.filter { $0.date >= date }.reduce(0) { $0 + TextRules.wordCount($1.text) }
    }
}

private actor QuietMicrophone: Recording {
    let level: @Sendable (Float) -> Void
    private var moving: Task<Void, Never>?
    init(level: @escaping @Sendable (Float) -> Void) { self.level = level }

    func start() {
        moving = Task { [level] in
            for step in 0..<40 {
                level(0.03 + 0.12 * Float(abs(sin(Double(step) * 0.9) * sin(Double(step) * 0.31))))
                await Task.yield()
            }
        }
    }

    func stop() -> [Float] { [] }
}

@MainActor
enum Demo {
    static let folder = ProcessInfo.processInfo.environment["EHKI_DEMO"]
    static var isOn: Bool { folder != nil }
    static var theme = ProcessInfo.processInfo.environment["EHKI_THEME"]
    private static var suites: [String] = []

    private static func quit() -> Never {
        for suite in suites {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
        }
        exit(0)
    }

    static func place(_ library: @escaping @Sendable () throws -> any DictationLibrary, allowed: Bool = true) -> Place {
        let suite = "ehki.demo.\(UUID().uuidString)"
        suites.append(suite)
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(theme, forKey: "theme")
        if ProcessInfo.processInfo.environment["EHKI_SHOTS"] != nil { defaults.set(LightOrDark.system.rawValue, forKey: "lightOrDark") }
        let place = Place(
            folder: URL(filePath: folder!).appending(path: UUID().uuidString), defaults: defaults, listensToKeys: false,
            showsEdgeMark: ProcessInfo.processInfo.environment["EHKI_SHOTS"] == nil,
            openLibrary: library, setLibraryAside: {}, canListen: { allowed }, canType: { allowed },
            microphones: { [Microphone(id: "demo", name: "MacBook Pro")] }, defaultMicrophone: { Microphone(id: "demo", name: "MacBook Pro") },
            makeRecorder: { _, level in QuietMicrophone(level: level) }, makeMeter: { _, level in QuietMicrophone(level: level) }
        )
        return withoutTouchingTheMac(place)
    }

    static func makeModel() -> AppModel {
        stayBehind()
        let wanted = ProcessInfo.processInfo.environment
        return wanted["EHKI_MOTION"] != nil || wanted["EHKI_LOOK"] == "menubar" ? moving() : isFirstRun ? firstRun() : full()
    }

    private static let pills: [DictationSession.Phase] = [
        .listening, .working, .finished(.written(.pasted, usedBackup: false)), .finished(.written(.refused, usedBackup: false)),
        .finished(.cancelled), .finished(.listenerFailed), .finished(.noSpeech),
    ]

    static func full(finished: Bool = true) -> AppModel {
        let items = samples()
        let model = AppModel(place: place { MemoryLibrary(items) })
        model.settings.finishedSetup = finished
        model.words.words = [
            Word(written: "deploy", heard: ["دبلوي", "ديبلوى"]), Word(written: "staging", heard: ["ستيجنج", "استيدجنج"]),
            Word(written: "checkout", heard: ["تشيك أوت"]), Word(written: "سارة", heard: ["صارة"]),
        ]
        return model
    }

    private static func samples() -> [Dictation] {
        let day = Calendar.current.startOfDay(for: .now)
        func item(_ days: Int, _ hour: Int, _ minute: Int, _ app: String, _ text: String, _ heard: String? = nil) -> Dictation {
            let start = Calendar.current.date(byAdding: .day, value: -days, to: day)!
            return Dictation(
                date: start + TimeInterval(hour * 3600 + minute * 60), text: text, heard: heard ?? text, appName: app, appBundleID: nil,
                listener: .tinyASR
            )
        }
        return [
            item(0, 10, 42, "Slack", "ابعتلي الـ screenshot بتاع صفحة الدفع لو سمحت.", "ابعتلي السكرينشوت بتاع صفحة الدفع لو سمحت."),
            item(0, 10, 15, "Xcode", "الزرار بيختفي لما اللغة تبقى عربي، محتاج نبص عليه في الـ staging.",
                 "الزرار بيختفي لما اللغة تبقى عربي، محتاج نبص عليه في الستيجنج."),
            item(0, 9, 58, "Safari", "Can you check why the first load is slow?"),
            item(0, 9, 31, "Notes", "هعمل ديبلوي للنسخة الجديدة بعد الغدا."),
            item(1, 17, 20, "Notes", "محتاجين نراجع الكلام اللي في أول شاشة قبل ما نسلمها."),
            item(1, 16, 5, "Mail", "Thanks, I will look at it tomorrow morning."),
            item(3, 13, 12, "Slack", "merge الـ pull request ده بعد الـ code review، والـ tests لازم تعدي الأول!",
                 "ميرج البول ريكويست ده بعد الكود ريفيو، والتستات لازم تعدي الأول!"),
            item(3, 11, 2, "رسائل", "عندنا إجتماع الساعة 5:30 مع سارة."),
        ]
    }

    static func run(_ model: AppModel) {
        if ProcessInfo.processInfo.environment["EHKI_MOTION"] != nil {
            stayInBackground()
            Task {
                if introWish != nil { await measureIntro() } else { await measureMotion(model) }
                quit()
            }
            return
        }
        guard let output = ProcessInfo.processInfo.environment["EHKI_SHOTS"] else {
            model.start()
            model.windows.show(model)
            return
        }
        stayInBackground()
        print("direction", NSApp.userInterfaceLayoutDirection.rawValue, "menu", NSApp.mainMenu?.items.map(\.title) ?? [])
        Task {
            if ProcessInfo.processInfo.environment["EHKI_TRY"] != nil {
                if isFirstRun { await tryPanel() } else { await tryWindow(into: URL(filePath: output)) }
                quit()
            }
            if introWish != nil {
                await showIntro(into: URL(filePath: output))
            } else if isFirstRun {
                await shootFirstRun(into: URL(filePath: output))
            } else if ProcessInfo.processInfo.environment["EHKI_LOOK"] != nil {
                if ProcessInfo.processInfo.environment["EHKI_LOOK"] == "menubar" { await shootMenuBar(model, into: URL(filePath: output)) }
                await shootLook(into: URL(filePath: output))
            } else if ProcessInfo.processInfo.environment["EHKI_GEMMA_SHOTS"] != nil {
                for name in [NSAppearance.Name.aqua, .darkAqua] {
                    NSApp.appearance = NSAppearance(named: name)
                    try? FileManager.default.createDirectory(at: URL(filePath: output), withIntermediateDirectories: true)
                    await shootGemma("\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")", into: URL(filePath: output))
                }
            } else if ProcessInfo.processInfo.environment["EHKI_UPDATE_SHOTS"] != nil {
                await shootUpdates(into: URL(filePath: output))
            } else if ProcessInfo.processInfo.environment["EHKI_MEETINGS"] != nil {
                await shootMeetings(into: URL(filePath: output))
            } else if ProcessInfo.processInfo.environment["EHKI_ICLOUD"] != nil {
                await shootICloud(into: URL(filePath: output))
            } else if ProcessInfo.processInfo.environment["EHKI_NUMBERS"] != nil {
                await shootNumbers(into: URL(filePath: output))
            } else {
                await shoot(into: URL(filePath: output))
            }
            quit()
        }
    }

    private static func tryWindow(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = full()
        model.start()
        await model.history.waitUntilDone()
        print("before", NSApp.activationPolicy().rawValue)
        model.navigation.fix(model.history.today.last!)
        model.windows.show(model)
        try? await Task.sleep(for: .milliseconds(500))
        print("open", NSApp.activationPolicy().rawValue, model.windows.main?.isVisible ?? false)
        guard let window = model.windows.main, let content = window.contentView else { return }
        let isArabic = AppLanguage.isArabic
        func click(_ x: Double, _ y: Double) async {
            for kind in [NSEvent.EventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: kind, location: NSPoint(x: x, y: content.bounds.height - y), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                    clickCount: kind == .mouseMoved ? 0 : 1, pressure: kind == .leftMouseDown ? 1 : 0
                )!
                window.sendEvent(event)
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
        print("key", window.isKeyWindow, "active", NSApp.isActive)
        await click(isArabic ? 710 : 90, 92)
        print("sidebar click works", model.navigation.page == .home)
        model.navigation.fix(model.history.today.last!)
        try? await Task.sleep(for: .milliseconds(300))
        await click(isArabic ? 523 : 432, 126)
        try? await Task.sleep(for: .milliseconds(300))
        print("typing in", window.firstResponder.map { String(describing: type(of: $0)) } ?? "")
        (window.firstResponder as? NSTextView)?.insertText("deploy", replacementRange: NSRange(location: NSNotFound, length: 0))
        try? await Task.sleep(for: .milliseconds(300))
        if let picture = picture(of: window) {
            try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?
                .write(to: folder.appending(path: "try-\(isArabic ? "ar" : "en").png"))
        }
        let enter = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36
        )!
        NSApp.postEvent(enter, atStart: false)
        try? await Task.sleep(for: .milliseconds(300))
        await model.history.waitUntilDone()
        print("fixed", model.history.today.last?.text ?? "", model.navigation.fixing == nil, model.words.words[0])
        model.settings.finishedSetup = false
        try? await Task.sleep(for: .milliseconds(300))
        print("first run microphone", model.microphoneCheck.state)
        window.performClose(nil)
        try? await Task.sleep(for: .milliseconds(300))
        print("closed", NSApp.activationPolicy().rawValue, "microphone", model.microphoneCheck.state)
    }

    private static func shoot(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let language = AppLanguage.code
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            let suffix = "\(language)-\(name == .aqua ? "light" : "dark")"
            for width in [800.0, 480.0] {
                let size = width > 500 ? suffix : "\(suffix)-narrow"
                for page in Page.allCases {
                    let model = full()
                    model.navigation.go(to: page)
                    await save(model, width: width, height: page == .settings ? 980 : 700, to: folder.appending(path: "\(page)-\(size).png"))
                }
                let fixing = full()
                let item = samples()[3]
                fixing.navigation.go(to: .history)
                await save(
                    PageFrame(model: fixing) { FixPage(model: fixing, dictation: item, selection: 1...1, correction: "deploy") },
                    width: width, height: 620, to: folder.appending(path: "fix-\(size).png")
                )
                let first = full(finished: false)
                await save(first, width: width, height: 780, to: folder.appending(path: "first-run-\(size).png"))
            }
            let mixed = full()
            mixed.navigation.go(to: .history)
            await save(
                PageFrame(model: mixed) { FixPage(model: mixed, dictation: samples()[6], selection: 2...3, correction: "PR") },
                width: 800, height: 620, to: folder.appending(path: "fix-mixed-\(suffix).png")
            )
            let warned = full()
            warned.navigation.go(to: .history)
            let ordinary = samples()[4]
            await save(
                PageFrame(model: warned) { FixPage(model: warned, dictation: ordinary, selection: 2...2, correction: "copy") },
                width: 800, height: 620, to: folder.appending(path: "fix-ordinary-\(suffix).png")
            )
            let open = samples()
            let opened = AppModel(place: place { MemoryLibrary(open) })
            opened.settings.finishedSetup = true
            opened.navigation.go(to: .history)
            await save(
                PageFrame(model: opened) { HistoryPage(model: opened, opened: open[1].id) },
                width: 800, height: 700, to: folder.appending(path: "history-open-\(suffix).png"), prepare: opened
            )
            let adding = full()
            adding.navigation.go(to: .words)
            await save(
                PageFrame(model: adding) { WordsPage(model: adding, editing: adding.words.words[0]) },
                width: 800, height: 780, to: folder.appending(path: "words-edit-\(suffix).png")
            )
            for page in [Page.home, .history, .words] {
                let empty = AppModel(place: place { MemoryLibrary() })
                empty.settings.finishedSetup = true
                empty.navigation.go(to: page)
                await save(empty, width: 800, height: 620, to: folder.appending(path: "\(page)-empty-\(suffix).png"))
            }
            let ready = place { MemoryLibrary() }
            for package in [ModelPackage.qwenCleo, .cohere] { fake(package, in: ready.folder) }
            let installed = AppModel(place: ready)
            installed.settings.finishedSetup = true
            installed.settings.listener = .cohere
            installed.navigation.go(to: .settings)
            await save(installed, width: 800, height: 1180, to: folder.appending(path: "settings-installed-\(suffix).png"))
            await save(
                MainView(model: installed), width: 800, height: 980, to: folder.appending(path: "settings-listeners-\(suffix).png"), prepare: installed
            ) { installed.navigation.wantsListeners = true }
            await save(
                MainView(model: installed), width: 800, height: 980, to: folder.appending(path: "settings-end-\(suffix).png"), prepare: installed
            ) { installed.navigation.wantsTranslation = true }
            let broken = AppModel(place: place({ throw LibraryError.keyMissing }, allowed: false))
            broken.settings.finishedSetup = true
            await save(broken, width: 800, height: 620, to: folder.appending(path: "home-problems-\(suffix).png"))
            await savePills(to: folder.appending(path: "pills-\(suffix).png"))
            await saveMarks(to: folder.appending(path: "marks-\(suffix).png"))
            await shootTranslation(suffix, into: folder)
        }
    }

    static func ways(problem: (any Error)? = nil, gemma: DemoTranslation = DemoTranslation(answers: "Gemma 4 12B")) -> [TranslatorID: TranslationWay] {
        let claude = DemoTranslation(answers: "~/.local/bin/claude", modelName: "Claude Example", problem: problem)
        let antigravity = DemoTranslation(answers: "~/.local/bin/agy", modelName: "Gemini Example", problem: problem)
        return [
            .chatGPT: .browser(DemoTranslation(problem: problem)), .gemma: .download(gemma), .claudeCode: .program(claude),
            .claudeKey: .key(DemoTranslation(answers: "…wxyz", modelName: "Claude Example", problem: problem)), .antigravity: .program(antigravity),
            .geminiKey: .key(DemoTranslation(answers: "…abcd", modelName: "Gemini Example", problem: problem)),
        ]
    }

    static func translating(
        _ isOn: Bool = true, problem: (any Error)? = nil, connected: [TranslatorID] = [.chatGPT],
        gemma: DemoTranslation = DemoTranslation(answers: "Gemma 4 12B"), memory: UInt64 = 48 << 30,
        updaters: [TranslatorID: any ProgramUpdating] = [:]
    ) async -> AppModel {
        let heard = samples()
        var items = heard
        items[0] = Dictation(
            date: heard[0].date, text: "Please send me a screenshot of the payment page.", heard: heard[0].heard, spoken: heard[0].text, appName: "Slack",
            appBundleID: nil, listener: .cohere
        )
        var place = place { [items] in MemoryLibrary(items) }
        place.translationWays = ways(problem: problem, gemma: gemma)
        place.memory = memory
        place.toolUpdaters = updaters
        let model = AppModel(place: place)
        model.settings.finishedSetup = true
        for id in connected {
            guard let account = model.translation.account(id) else { continue }
            if case .key = account.way { account.connect(key: "example") } else { account.connect() }
            await account.waitUntilDone()
            account.isWelcoming = false
        }
        if problem == nil { model.translation.isOn = isOn }
        return model
    }

    static func translate(_ model: AppModel, asking: TranslatorID? = nil) -> some View {
        PageFrame(model: model) {
            PageView(title: "Settings") {
                SectionTitle("Translate")
                TranslationSettings(model: model, asking: asking)
            }
        }
    }

    private static func shootGemma(_ suffix: String, into folder: URL) async {
        for width in [800.0, 480.0] {
            let size = width > 500 ? suffix : "\(suffix)-narrow"
            func shoot(_ name: String, _ model: AppModel) async {
                await model.translation.start()
                model.navigation.go(to: .settings)
                await save(translate(model), width: width, height: 780, to: folder.appending(path: "gemma-\(name)-\(size).png"))
            }
            await shoot("offer", await translating(connected: []))
            await shoot("small-mac", await translating(connected: [], memory: 16 << 30))
            await shoot("paused", await translating(connected: [], gemma: DemoTranslation(part: 0.45)))
            await shoot("ready", await translating(connected: [.gemma]))
            await shoot("both", await translating(connected: [.chatGPT, .gemma]))
            await shoot("no-space", await translating(
                problem: ModelStoreError.notEnoughSpace(needed: 1), connected: [.gemma], gemma: DemoTranslation(problem: ModelStoreError.notEnoughSpace(needed: 1))
            ))
            let loading = await translating(connected: [], gemma: DemoTranslation(part: 0.45, isStuck: true))
            loading.translation.account(.gemma)?.connect()
            await shoot("loading", loading)
            loading.translation.cancelConnecting()
        }
        let model = await translating(connected: [.gemma])
        _ = try? await model.translation.translator?.translate("نص")
        let list = VStack(spacing: 4) {
            ForEach([TranslationProblem.signedOut, .tooSlow, .failed, .missingNumber], id: \.self) { problem in
                PillView(model: model, sample: .finished(.written(.pasted, usedBackup: false)), sampleProblem: problem).frame(height: 58)
            }
        }
        .frame(width: 580).padding().background(Color(white: 0.55))
        await save(list, width: 612, height: 290, to: folder.appending(path: "gemma-pills-\(suffix).png"))
    }

    private static func shootTranslation(_ suffix: String, into folder: URL) async {
        for width in [800.0, 480.0] {
            let size = width > 500 ? suffix : "\(suffix)-narrow"
            for (name, problem) in [("connected", nil), ("declined", SignInProblem.declined)] {
                let model = await translating(problem: problem)
                model.navigation.go(to: .settings)
                await save(translate(model), width: width, height: 860, to: folder.appending(path: "translate-\(name)-\(size).png"))
            }
            await save(await translating(), width: width, height: 620, to: folder.appending(path: "home-english-\(size).png"))
            let several = await translating(connected: [.chatGPT, .claudeCode, .geminiKey])
            several.translation.choose(.claudeCode)
            several.translation.account(.geminiKey)?.switchOn(false)
            several.navigation.go(to: .settings)
            await save(translate(several), width: width, height: 1180, to: folder.appending(path: "translate-several-\(size).png"))
            for id in [TranslatorID.claudeCode, .claudeKey, .antigravity, .geminiKey] {
                let asking = await translating(connected: [])
                asking.navigation.go(to: .settings)
                await save(translate(asking, asking: id), width: width, height: 860, to: folder.appending(path: "translate-ask-\(id)-\(size).png"))
            }
            let missing = await translating(problem: SignInProblem.notInstalled, connected: [.claudeCode])
            missing.navigation.go(to: .settings)
            await save(translate(missing), width: width, height: 860, to: folder.appending(path: "translate-missing-\(size).png"))
        }
        let fixing = await translating()
        fixing.start()
        await fixing.history.waitUntilDone()
        let item = fixing.history.today[0]
        fixing.navigation.go(to: .history)
        await save(
            PageFrame(model: fixing) { FixPage(model: fixing, dictation: item) }, width: 800, height: 420,
            to: folder.appending(path: "fix-english-\(suffix).png")
        )
        let list = VStack(spacing: 4) {
            ForEach(TranslationProblem.allCases, id: \.self) { problem in
                PillView(model: fixing, sample: .finished(.written(.pasted, usedBackup: false)), sampleProblem: problem).frame(height: 58)
            }
            PillView(model: fixing, sample: .finished(.written(.refused, usedBackup: false)), sampleProblem: .offline).frame(height: 58)
        }
        .frame(width: 580).padding().background(Color(white: 0.55))
        await save(list, width: 612, height: 680, to: folder.appending(path: "pills-english-\(suffix).png"))
    }

    static func fake(_ package: ModelPackage, in folder: URL) {
        let folder = folder.appending(path: "Models/\(package.folder)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in package.files {
            let path = folder.appending(path: file.name)
            FileManager.default.createFile(atPath: path.path, contents: nil)
            try? FileHandle(forWritingTo: path).truncate(atOffset: UInt64(file.bytes))
        }
    }

    private static func savePills(to file: URL) async {
        let model = full()
        let list = VStack(spacing: 4) {
            ForEach(pills.indices, id: \.self) { index in
                PillView(model: model, sample: pills[index]).frame(height: 58)
            }
        }
            .padding().frame(width: 580).background(Color(white: 0.55))
        await save(list, width: 580, height: Double(pills.count) * 62 + 30, to: file)
    }

    private static let marks: [EdgeMarkState] = [
        .ready, .starting, .listening, .writing, .blocked(.microphone), .blocked(.accessibility), .blocked(.keyboard),
    ]

    static func saveMarks(to file: URL) async {
        let keys = SpeakingKeys.title(of: SpeakingKeys.standard)
        func mark(_ state: EdgeMarkState, _ edge: ScreenEdge, _ isPointedAt: Bool) -> some View {
            let look = EdgeMarkLook()
            (look.state, look.edge, look.isPointedAt) = (state, edge, isPointedAt)
            let (thickness, length) = (state.thickness(isPointedAt: isPointedAt), state.length(isPointedAt: isPointedAt))
            return EdgeMarkView(look: look) { 0.12 }.environment(\.colorScheme, .dark)
                .frame(width: edge.isSide ? thickness : length, height: edge.isSide ? length : thickness)
        }
        func speaks(_ state: EdgeMarkState) -> Bool {
            if case .blocked = state { true } else { state == .ready }
        }
        let sheet = HStack(spacing: 0) {
            ForEach([Color.white, Color(white: 0.5), .black], id: \.self) { background in
                VStack(spacing: 10) {
                    ForEach(marks.indices, id: \.self) { index in
                        HStack(spacing: 8) {
                            mark(marks[index], .left, false).frame(width: 40, alignment: .leading)
                            mark(marks[index], .left, true)
                            if speaks(marks[index]) { EdgeMarkLabel(state: marks[index], keys: keys).followsAppLanguage().environment(\.colorScheme, .dark) }
                            Spacer(minLength: 0)
                            mark(marks[index], .right, false)
                        }
                        .frame(height: 60)
                    }
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(marks.prefix(5).indices, id: \.self) { mark(marks[$0], .bottom, false) }
                    }
                    HStack(alignment: .bottom, spacing: 10) {
                        ForEach(marks.prefix(5).indices, id: \.self) { mark(marks[$0], .bottom, true) }
                    }
                }
                .frame(width: 620, height: 600)
                .background(background)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        await save(sheet, width: 1860, height: 600, to: file)
    }

    private typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    static func picture(of window: NSWindow) -> CGImage? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        return capture(.null, CGWindowListOption.optionIncludingWindow.rawValue, UInt32(window.windowNumber),
                       CGWindowImageOption.boundsIgnoreFraming.rawValue)?.takeRetainedValue()
    }

    private static func textView(in view: NSView?) -> NSTextView? {
        view as? NSTextView ?? view?.subviews.lazy.compactMap(textView).first
    }

    private static func save(_ model: AppModel, width: Double, height: Double, to file: URL) async {
        await save(MainView(model: model), width: width, height: height, to: file, prepare: model)
    }

    static func save(
        _ view: some View, width: Double, height: Double, to file: URL, prepare model: AppModel? = nil, typing text: String? = nil,
        then change: (() -> Void)? = nil
    ) async {
        model?.start()
        await model?.history.waitUntilDone()
        let owner = model ?? full()
        let window = LooksActive.make()
        window.contentViewController = NSHostingController(rootView: view.followsAppLanguage().themed(owner.settings)
            .environment(\._colorSchemeContrast, ProcessInfo.processInfo.environment["EHKI_CONTRAST"] == nil ? .standard : .increased))
        window.setContentSize(NSSize(width: width, height: height))
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(450))
        await model?.history.waitUntilDone()
        if let text {
            textView(in: window.contentView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
            try? await Task.sleep(for: .milliseconds(200))
        }
        if let change {
            change()
            try? await Task.sleep(for: .milliseconds(400))
        }
        window.layoutIfNeeded()
        if let picture = picture(of: window) {
            try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?.write(to: file)
        }
        window.delegate = nil
        window.orderOut(nil)
    }
}

struct PageFrame<Content: View>: View {
    let model: AppModel
    @ViewBuilder let content: Content

    var body: some View {
        WindowFrame(model: model) { content }
    }
}
#endif
