#if DEBUG
import AppKit
import EhkiCore
import SwiftUI

final class LooksActive: EhkiWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    @objc(hasKeyAppearance) var looksKey: Bool { true }
    @objc(hasMainAppearance) var looksMain: Bool { true }
    @objc(_hasActiveAppearance) var looksActive: Bool { true }

    static func make() -> LooksActive {
        let window = LooksActive(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 620),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        return window
    }

    override func constrainFrameRect(_ frame: NSRect, to _: NSScreen?) -> NSRect { frame }

    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        responder is NSText || responder is NSTextField ? false : super.makeFirstResponder(responder)
    }
}

extension Demo {
    static func shootLook(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = ProcessInfo.processInfo.environment["EHKI_LOOK"] ?? ""
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            let suffix = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")"
            if wanted.contains("themes") {
                for theme in ThemeName.allCases {
                    Demo.theme = theme.rawValue
                    for page in [Page.home, .settings] { await shoot(page, "\(page)-\(theme)-\(suffix)", into: folder) }
                }
                Demo.theme = nil
            }
            if wanted.contains("pills") {
                let states = await pillStates()
                let sheet = LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(states.indices, id: \.self) { states[$0].frame(height: 76) }
                }
                .padding(20).frame(width: 1240).frame(maxHeight: .infinity).background(Palette.page)
                for theme in wanted.contains("all") ? ThemeName.allCases : [.standard] {
                    Demo.theme = theme.rawValue
                    let height = Double((states.count + 1) / 2) * 84 + 50
                    await save(sheet, width: 1240, height: height, to: folder.appending(path: "pills-\(theme)-\(suffix).png"))
                }
                Demo.theme = nil
            }
            if wanted.contains("edge"), name == .aqua { await saveMarks(to: folder.appending(path: "edge-\(AppLanguage.code).png")) }
            if wanted.contains("marks") {
                await save(MarkSheet(), width: 760, height: 250, to: folder.appending(path: "mark-\(suffix).png"))
            }
            if wanted.contains("pages") {
                for page in Page.allCases { await shoot(page, "\(page)-\(suffix)", into: folder) }
            }
        }
    }

    private static func pillStates() async -> [PillView] {
        let keys = SpeakingKeys.standard[0]
        let speaking = PillMark.Still(loudness: 0.7)
        let turned = PillMark.Still(turn: 48)
        func view(_ model: AppModel, _ still: PillMark.Still? = nil) -> PillView { PillView(model: model, sampleMark: still) }
        func sample(_ model: AppModel, _ outcome: DictationSession.Outcome, _ problem: TranslationProblem? = nil) -> PillView {
            PillView(model: model, sample: .finished(outcome), sampleProblem: problem)
        }
        func translating() async -> AppModel {
            let stuck = DemoTranslation(isStuck: true)
            let model = moving(answer: "ابعتلي الصورة", translator: [.chatGPT: .browser(stuck)])
            model.translation.account(.chatGPT)?.connect()
            await model.translation.account(.chatGPT)?.waitUntilDone()
            model.translation.isOn = true
            return model
        }
        let (held, free, blocked, thinking, ignored, hinting) = (moving(), moving(), moving(isLocked: true), moving(), moving(), moving())
        let (english, translated) = (await translating(), await translating())
        for model in [held, free, blocked, thinking, ignored, hinting, english, translated] { model.checkPermissions() }
        for model in [held, ignored, english] { model.receive(.holdDown(keys), at: 1) }
        for model in [free, blocked, thinking, translated] { model.toggleFromMenu() }
        hinting.receive(.holdDown(keys), at: 1)
        hinting.receive(.holdUp, at: 1.05)
        try? await Task.sleep(for: .seconds(1.5))
        for model in [thinking, translated] { model.toggleFromMenu() }
        ignored.receive(.holdUp, at: 3)
        try? await Task.sleep(for: .milliseconds(300))
        ignored.receive(.holdDown(keys), at: 4)
        try? await Task.sleep(for: .milliseconds(600))
        let plain = full()
        return [
            view(held, speaking), view(free, speaking), view(english, speaking), view(thinking, turned), view(translated, PillMark.Still(turn: -30)),
            sample(plain, .written(.inserted, usedBackup: false)), sample(plain, .written(.pasted, usedBackup: false)),
            sample(plain, .written(.refused, usedBackup: false)), sample(plain, .listenerFailed),
            sample(plain, .written(.inserted, usedBackup: false), .offline), sample(plain, .noSpeech), sample(plain, .cancelled),
            view(hinting), view(blocked, speaking), view(ignored), PillView(model: plain, sample: .starting), sample(plain, .microphoneFailed),
            sample(plain, .written(.inserted, usedBackup: true)), sample(plain, .written(.pasted, usedBackup: true)),
            sample(plain, .written(.refused, usedBackup: false), .offline), sample(plain, .written(.inserted, usedBackup: false), .overLimit),
            sample(plain, .written(.pasted, usedBackup: false), .signedOut),
        ]
    }

    private static func shoot(_ page: Page, _ name: String, into folder: URL) async {
        let model = full()
        let width = Double(ProcessInfo.processInfo.environment["EHKI_WIDTH"] ?? "") ?? 800
        model.navigation.go(to: page)
        await save(
            MainView(model: model), width: width, height: page == .settings ? (width < 600 ? 2600 : 1330) : 640, to: folder.appending(path: "\(name).png"), prepare: model
        )
    }
}

private struct MarkSheet: View {
    var body: some View {
        HStack(spacing: 24) {
            MarkView(form: .large, size: 168)
            MarkView(form: .middle, size: 64)
            MarkView(form: .small, size: 27)
            ForEach([MenuBarMark.State.waiting, .recording, .thinking], id: \.self) { state in
                VStack(spacing: 20) {
                    Image(nsImage: MenuBarMark.picture(state, step: 4)).resizable().frame(width: 72, height: 72)
                    Image(nsImage: MenuBarMark.picture(state))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.page)
    }
}
#endif
