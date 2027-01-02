#if DEBUG
import AppKit
import EhkiCore
import SwiftUI

extension Demo {
    static var introWish: String? { ProcessInfo.processInfo.environment["EHKI_INTRO"] }
    private static var environment: [String: String] { ProcessInfo.processInfo.environment }

    private static func introPage(_ scene: IntroScene, _ clock: IntroClock, _ model: AppModel, isReplaying: Bool = false) -> some View {
        WindowFrame(navigation: nil) {
            VStack(spacing: 0) {
                if !isReplaying { StepRow(current: .look).frame(maxWidth: 628).padding(.top, 4).padding(.bottom, 10) }
                IntroView(keys: introKeys, edge: introEdge, isReplaying: isReplaying, scene: scene, clock: clock) {}
            }
        }
        .environment(\._accessibilityReduceMotion, environment["EHKI_STILL"] != nil)
    }

    private static var introEdge: ScreenEdge? {
        switch environment["EHKI_EDGE"] {
        case "left": .left
        case "bottom": .bottom
        case "none": nil
        default: .right
        }
    }

    private static var introKeys: [SpeakingKeys] {
        switch environment["EHKI_KEYS"] {
        case "press": [SpeakingKeys([.leftControl], key: 49, style: .press)]
        case "double": [SpeakingKeys([.rightCommand], style: .doublePress)]
        default: SpeakingKeys.standard
        }
    }

    private static var introSize: (width: Double, height: Double) {
        let parts = (environment["EHKI_SIZE"] ?? "800x680").split(separator: "x").compactMap { Double($0) }
        return (parts[0], parts[1])
    }

    private static var introStory: AppModel {
        let model = full(finished: false)
        NSApp.appearance = NSAppearance(named: environment["EHKI_DARK"] == nil ? .aqua : .darkAqua)
        return model
    }

    static func showIntro(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wish = introWish ?? ""
        if wish == "film" { return await filmIntro(into: folder) }
        if wish == "try" { return await tryIntro() }
        if wish == "about" {
            let model = introStory
            let page = About(model: model).padding(20).frame(maxHeight: .infinity).background(Palette.page)
            for width in [620.0, 460] {
                let view = page.environment(\.isNarrow, width < 500)
                await save(view, width: width, height: 220, to: folder.appending(path: "about-\(AppLanguage.code)-\(Int(width)).png"), prepare: model)
            }
            return
        }
        if wish == "sizes" { return await shootSizes(into: folder) }
        let model = introStory
        for part in wish.split(separator: ",") {
            let numbers = part.split(separator: "@").compactMap { Double($0) }
            guard let first = numbers.first, let scene = IntroScene(rawValue: Int(first)) else { continue }
            let time = numbers.count > 1 ? numbers[1] : scene.still
            let name = environment["EHKI_NAME"] ?? "\(AppLanguage.code)-\(environment["EHKI_DARK"] == nil ? "light" : "dark")"
            let clock = environment["EHKI_STILL"] == nil ? IntroClock(heldAt: time) : IntroClock()
            await save(
                introPage(scene, clock, model), width: introSize.width, height: introSize.height,
                to: folder.appending(path: "\(name)-\(Int(first))-\(String(format: "%04.1f", time)).png"), prepare: model
            )
        }
    }

    private static func tryIntro() async {
        let model = firstRun()
        let window = LooksActive.make()
        window.contentViewController = NSHostingController(rootView: MainView(model: model).followsAppLanguage().themed(model.settings))
        window.setContentSize(NSSize(width: introSize.width, height: introSize.height))
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderFrontRegardless()
        func report(_ name: String) async {
            try? await Task.sleep(for: .milliseconds(400))
            print("==", name, "step", model.firstRun.step, "showing", model.firstRun.isShowing, "finished", model.settings.finishedSetup)
        }
        func press(_ name: String, _ characters: String, _ code: UInt16) async {
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: code > 120 ? [.numericPad, .function] : [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            )!
            print("taken", window.performKeyEquivalent(with: event))
            await report(name)
        }
        let (left, right) = ("\u{F702}", "\u{F703}")
        await report("opened")
        await press("right", right, 124)
        await press("left", left, 123)
        await press("return", "\r", 36)
        await press("return", "\r", 36)
        await press("return", "\r", 36)
        await press("return at the end", "\r", 36)
        model.settings.finishedSetup = true
        model.firstRun.replay()
        await report("replay")
        await press("escape", "\u{1B}", 53)
    }

    private static func shootSizes(into folder: URL) async {
        let model = introStory
        let movements = QandeelMovement.all
        let sheet = VStack(spacing: 0) {
            ForEach([120.0, 54, 34, 24, 18, 11], id: \.self) { radius in
                HStack(spacing: 0) {
                    ForEach(movements.indices, id: \.self) { index in QandeelSample(movement: movements[index], radius: radius) }
                }
                .frame(height: radius * 3.6 + 10)
            }
        }
        .background(Palette.card)
        await save(sheet, width: 1900, height: 990, to: folder.appending(path: "sizes-\(environment["EHKI_DARK"] == nil ? "light" : "dark").png"), prepare: model)
    }

    private static func filmIntro(into folder: URL) async {
        let model = introStory
        var number = 0
        for scene in IntroScene.allCases {
            let clock = IntroClock(heldAt: 0)
            let window = LooksActive.make()
            window.contentViewController = NSHostingController(
                rootView: introPage(scene, clock, model).followsAppLanguage().themed(model.settings)
            )
            window.setContentSize(NSSize(width: introSize.width, height: introSize.height))
            window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
            window.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(500))
            for frame in 0..<Int((scene.still + 1.3) * 30) {
                clock.heldTime = min(Double(frame) / 30, scene.still)
                try? await Task.sleep(for: .milliseconds(12))
                window.contentView?.layoutSubtreeIfNeeded()
                CATransaction.flush()
                guard let picture = picture(of: window) else { continue }
                try? NSBitmapImageRep(cgImage: picture).representation(using: .jpeg, properties: [.compressionFactor: 0.95])?
                    .write(to: folder.appending(path: String(format: "%05d.jpg", number)))
                number += 1
            }
            window.orderOut(nil)
        }
        print("frames", number)
    }

    static func measureIntro() async {
        let seconds = Double(environment["EHKI_MOTION"] ?? "") ?? 5
        let model = introStory
        model.start()
        let scenes = IntroScene.allCases.filter(wanted)
        for scene in scenes {
            let clock = IntroClock()
            let window = LooksActive.make()
            window.contentViewController = NSHostingController(
                rootView: introPage(scene, clock, model).followsAppLanguage().themed(model.settings)
            )
            window.setContentSize(NSSize(width: introSize.width, height: introSize.height))
            window.setFrameOrigin(NSPoint(x: 40, y: 40))
            window.level = .floating
            window.ignoresMouseEvents = true
            window.orderFrontRegardless()
            func report(_ name: String, _ seconds: Double, settle: Double = 1) async {
                try? await Task.sleep(for: .seconds(settle))
                let before = clock.frames
                await measure("scene \(scene), \(name)", seconds, settle: 0)
                print("   frames a second", String(format: "%.1f", Double(clock.frames - before) / seconds), "active", NSApp.isActive, "key window", NSApp.keyWindow != nil, "on screen", window.occlusionState.contains(.visible))
            }
            await report("playing", environment["EHKI_STILL"] == nil ? scene.length - 2 : seconds)
            if scene == .cursor || scene == .keys, environment["EHKI_STILL"] == nil {
                let cover = NSWindow(contentRect: window.frame.insetBy(dx: -20, dy: -20), styleMask: .borderless, backing: .buffered, defer: false)
                cover.isReleasedWhenClosed = false
                cover.backgroundColor = .darkGray
                cover.level = .floating
                cover.ignoresMouseEvents = true
                cover.orderFrontRegardless()
                await report("covered", seconds, settle: 2)
                cover.orderOut(nil)
                await report("uncovered", 3)
                window.orderOut(nil)
                await report("hidden", seconds, settle: 2)
                window.orderFrontRegardless()
                let left = scene.playTime - clock.time(at: .now)
                print("   left to play", left)
                await report("finished", seconds, settle: left + 2)
            }
            window.orderOut(nil)
        }
    }

    private static func wanted(_ scene: IntroScene) -> Bool { environment["EHKI_SCENE"].map { Int($0) == scene.rawValue } ?? true }
}

private struct QandeelSample: View {
    let movement: QandeelMovement
    let radius: Double
    @Environment(\.themeColors) private var colors

    private static let stills = [0.45, 1.2, 2.6, 2.1, 1.85, 0.62]

    var body: some View {
        Canvas { context, size in
            let time = Self.stills[QandeelMovement.all.firstIndex { $0.length == movement.length && $0.pose(at: 0.3) == movement.pose(at: 0.3) } ?? 0]
            Qandeel(radius: radius, time: time) { moment in
                var pose = movement.pose(at: moment)
                pose.center = CGPoint(x: size.width / 2 + pose[.across] * radius, y: radius * 1.35 + pose[.down] * radius)
                return pose
            }
            .draw(in: context, colors: colors, loudness: ProcessInfo.processInfo.environment["EHKI_NO_BARS"] == nil ? 0.5 : nil)
        }
        .frame(width: 310)
    }
}
#endif
