#if DEBUG
import AppKit
import EhkiCore
import SwiftUI

@MainActor
final class FakePermissions {
    var canListen = false
    var canType = false
    var areKeysRunning = true
    var canAskForMicrophone = true
}

extension Demo {
    static var isFirstRun: Bool { ProcessInfo.processInfo.environment["EHKI_FIRST_RUN"] != nil }
    static var isShooting: Bool { ProcessInfo.processInfo.environment["EHKI_SHOTS"] != nil }

    static func withoutTouchingTheMac(_ place: Place) -> Place {
        var place = place
        place.canAskForMicrophone = { true }
        place.askForMicrophone = {}
        place.askForAccessibility = {}
        place.openPrivacy = { print("open", $0) }
        place.showInFinder = { print("show in Finder") }
        place.reopen = { print("reopen") }
        if isShooting, isFirstRun {
            place.present = { _, _, _ in }
            place.hide = { _ in }
            place.float = { _ in }
        }
        return place
    }

    static func firstRun(_ permissions: FakePermissions = FakePermissions(), turnsOnAfter wait: Duration = .seconds(6)) -> AppModel {
        var place = place { MemoryLibrary() }
        place.canListen = { permissions.canListen }
        place.canType = { permissions.canType }
        place.areKeysRunning = { permissions.areKeysRunning }
        place.canAskForMicrophone = { permissions.canAskForMicrophone }
        place.askForMicrophone = { permissions.canListen = true }
        place.askForAccessibility = {
            Task {
                try? await Task.sleep(for: wait)
                permissions.canType = true
            }
        }
        return AppModel(place: place)
    }

    private static func allow(listen: Bool, type: Bool, keys: Bool = true, canAsk: Bool = true, hasLanguage: Bool = true, hasLook: Bool = true) -> (AppModel, FakePermissions) {
        let permissions = FakePermissions()
        permissions.canListen = listen
        permissions.canType = type
        permissions.areKeysRunning = keys
        permissions.canAskForMicrophone = canAsk
        let model = firstRun(permissions, turnsOnAfter: .seconds(3600))
        if hasLanguage { model.settings.interfaceLanguage = InterfaceLanguage(rawValue: AppLanguage.code) ?? .english }
        model.settings.choseLook = hasLook
        model.checkPermissions()
        return (model, permissions)
    }

    static func tryPanel() async {
        let (model, permissions) = allow(listen: true, type: false)
        model.askForAccessibility()
        guard let panel = model.firstRun.panel.panel, let content = panel.contentView else { return print("no panel") }
        panel.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        panel.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(400))
        func click(_ fromStart: Double, _ fromBottom: Double) async {
            let x = AppLanguage.isArabic ? content.bounds.width - fromStart : fromStart
            for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(
                    with: kind, location: NSPoint(x: x, y: fromBottom), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: kind == .leftMouseDown ? 1 : 0
                )!
                panel.sendEvent(event)
                try? await Task.sleep(for: .milliseconds(60))
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
        func report(_ name: String) {
            print(name, model.firstRun.access.state, "active", NSApp.isActive, "key", panel.isKeyWindow, "size", panel.frame.size, "top", panel.frame.maxY)
        }
        report("before")
        await click(211, 62)
        report("clicked not in the list")
        await click(190, 28)
        report("clicked already on")
        permissions.canType = true
        model.checkPermissions()
        try? await Task.sleep(for: .milliseconds(300))
        report("turned on")
    }

    static func shootFirstRun(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let isDark = ProcessInfo.processInfo.environment["EHKI_DARK"] != nil
        for name in [isDark ? NSAppearance.Name.darkAqua : .aqua] {
            NSApp.appearance = NSAppearance(named: name)
            let suffix = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")"
            func page(_ name: String, _ model: AppModel, width: Double = 800) async {
                await save(MainView(model: model), width: width, height: 620, to: folder.appending(path: "\(name)-\(suffix).png"))
            }
            func panel(_ name: String, _ model: AppModel) async {
                guard let panel = model.firstRun.panel.panel else { return print("no panel", name) }
                await shoot(panel, to: folder.appending(path: "\(name)-\(suffix).png"))
            }

            await page("0-language", allow(listen: false, type: false, hasLanguage: false).0)
            await page("0-language-narrow", allow(listen: false, type: false, hasLanguage: false).0, width: 480)
            await page("0-theme", allow(listen: false, type: false, hasLook: false).0)
            await page("0-theme-narrow", allow(listen: false, type: false, hasLook: false).0, width: 480)
            await page("1-look", allow(listen: false, type: false).0)
            await page("1-look-narrow", allow(listen: false, type: false).0, width: 480)
            let replayed = allow(listen: true, type: true).0
            replayed.settings.finishedSetup = true
            replayed.firstRun.replay()
            await page("1-look-replayed", replayed)

            let (asking, _) = allow(listen: false, type: false)
            asking.firstRun.goOn()
            await page("2-microphone", asking)
            let (refused, _) = allow(listen: false, type: false, canAsk: false)
            refused.firstRun.goOn()
            await page("2-microphone-refused", refused)
            let (hearing, _) = allow(listen: true, type: false)
            hearing.firstRun.goBack()
            await page("2-microphone-allowed", hearing)

            let (model, permissions) = allow(listen: true, type: false)
            await page("3-accessibility-before", model)
            await page("3-accessibility-before-narrow", model, width: 480)
            model.askForAccessibility()
            await panel("3-panel-waiting", model)
            model.firstRun.help(.notInList)
            await panel("3-panel-not-in-list", model)
            model.firstRun.help(.alreadyOn)
            await panel("3-panel-already-on", model)
            permissions.canType = true
            model.checkPermissions()
            await panel("3-panel-turned-on", model)

            let (starting, late) = allow(listen: true, type: false, keys: false)
            late.canType = true
            starting.checkPermissions()
            await page("3-accessibility-starting", starting)
            for _ in 0..<3 { starting.checkPermissions() }
            await page("3-accessibility-keys-failed", starting)

            await page("4-try", allow(listen: true, type: true).0)
            await page("4-try-narrow", allow(listen: true, type: true).0, width: 480)
            let silent = allow(listen: true, type: true).0
            silent.firstRun.hear(.finished(.noSpeech), inBox: true)
            await page("4-try-heard-nothing", silent)
            let missed = allow(listen: true, type: true).0
            missed.firstRun.hear(.finished(.written(.refused, usedBackup: false)), inBox: true)
            await page("4-try-missed", missed)
            let done = allow(listen: true, type: true).0
            done.firstRun.hear(.finished(.written(.inserted, usedBackup: false)), inBox: true)
            await save(
                MainView(model: done), width: 800, height: 620, to: folder.appending(path: "4-try-arrived-\(suffix).png"),
                typing: "ابعتلي الـ screenshot قبل الاجتماع."
            )

            let (later, _) = allow(listen: true, type: false)
            later.settings.finishedSetup = true
            await page("5-home-turned-off", later)
            let (broken, _) = allow(listen: true, type: true, keys: false)
            broken.settings.finishedSetup = true
            for _ in 0..<3 { broken.checkPermissions() }
            await page("5-home-keys-failed", broken)
        }
    }

    private static func shoot(_ panel: NSPanel, to file: URL) async {
        panel.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        panel.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(450))
        if let picture = picture(of: panel) {
            try? NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])?.write(to: file)
        }
        panel.orderOut(nil)
    }
}
#endif
