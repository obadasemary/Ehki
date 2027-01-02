#if DEBUG
import AppKit
import EhkiCore
import EhkiTranslation
import SwiftUI

extension Demo {
    static func shootUpdates(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            for width in [800.0, 480.0] {
                let suffix = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")\(width > 500 ? "" : "-narrow")"
                await shootTools(suffix, width: width, into: folder)
                await shootListeners(suffix, width: width, into: folder)
                await shootRestart(suffix, width: width, into: folder)
            }
        }
    }

    private static func shootTools(_ suffix: String, width: Double, into folder: URL) async {
        let states: [(String, DemoUpdater, DemoUpdater, Bool)] = [
            ("offered", DemoUpdater(), DemoUpdater("1.6.7", newest: "1.6.8"), false),
            ("claude-app", DemoUpdater(owner: .claudeApp), DemoUpdater("1.6.7", newest: "1.6.7"), false),
            ("running", DemoUpdater(isStuck: true), DemoUpdater("1.6.7", newest: "1.6.8", owner: .unknown), true),
            ("finished", DemoUpdater(), DemoUpdater("1.6.7", newest: "1.6.8", after: .failure(.failed), tool: "agy"), true),
        ]
        for (name, claude, antigravity, isStarted) in states {
            let model = await translating(
                connected: [.gemma, .claudeCode, .antigravity], gemma: DemoTranslation(answers: "Gemma 4 12B", isOutdated: name == "offered"),
                updaters: [.claudeCode: claude, .antigravity: antigravity]
            )
            if isStarted { for account in model.translation.accounts { await account.lookForUpdates() } }
            if isStarted {
                for id in [TranslatorID.claudeCode, .antigravity] { model.translation.account(id)?.updateTool() }
                if name == "finished" {
                    for account in model.translation.accounts { await account.toolUpdate?.waitUntilDone() }
                }
            }
            model.navigation.go(to: .settings)
            await save(translate(model), width: width, height: 1500, to: folder.appending(path: "updates-\(name)-\(suffix).png"))
        }
    }

    private static func shootRestart(_ suffix: String, width: Double, into folder: URL) async {
        let model = AppModel(place: place { MemoryLibrary() })
        model.settings.finishedSetup = true
        model.navigation.go(to: .settings)
        model.updates.reminder.show("0.1.1", askedByUser: false)
        await save(WindowFrame(model: model) { SettingsPage(model: model).defaultScrollAnchor(.bottom) }, width: width, height: 620, to: folder.appending(path: "update-waiting-\(suffix).png"))
        _ = model.updates.reminder.takeOver("0.1.1", isCritical: false) {}
        await save(WindowFrame(model: model) { SettingsPage(model: model).defaultScrollAnchor(.bottom) }, width: width, height: 620, to: folder.appending(path: "update-restart-\(suffix).png"))
    }

    private static func shootListeners(_ suffix: String, width: Double, into folder: URL) async {
        let place = place { MemoryLibrary() }
        fake(.qwenCleo, in: place.folder)
        fake(.cohere, in: place.folder)
        let file = ModelPackage.cohere.files[0]
        try? Data(#"{"\#(file.name)":{"bytes":\#(file.bytes),"sha256":"older"}}"#.utf8)
            .write(to: place.folder.appending(path: "Models/Cohere/checked.json"))
        let model = AppModel(place: place)
        model.settings.finishedSetup = true
        model.settings.listener = .cohere
        model.navigation.go(to: .settings)
        for update in model.modelUpdates.values { await update.check() }
        await save(
            PageFrame(model: model) { PageView(title: "Settings") { ListenerCards(model: model) } }, width: width, height: 620,
            to: folder.appending(path: "updates-listeners-\(suffix).png")
        )
    }
}
#endif
