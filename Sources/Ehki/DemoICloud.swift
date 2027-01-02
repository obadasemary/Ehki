#if DEBUG
import AppKit
import CryptoKit
import EhkiCore
import EhkiLibrary
import EhkiMeetings
import EhkiSync
import SwiftUI

extension Demo {
    private static func sharing(
        _ server: FakeICloud, keys: FakeSharedKeys = FakeSharedKeys(), items: [Dictation] = [], words: [Word] = [], meetings: [Meeting] = [], account: CloudAccount = .ready("demo"),
        sharesKeychain: Bool = true, finished: Bool = true
    ) async -> (AppModel, FakeCloud) {
        let cloud = FakeCloud(server, account: account)
        var place = place { MemoryLibrary(items) }
        place.iCloud = ICloudParts(cloud: cloud, keys: keys, sharesKeychain: { sharesKeychain })
        let (folder, key) = (place.meetingsFolder, SymmetricKey(size: .bits256))
        place.openMeetings = { try MeetingStore(folder: folder, key: key) }
        if let store = try? MeetingStore(folder: folder, key: key) { for meeting in meetings { try? await store.save(meeting) } }
        let model = AppModel(place: place)
        if !words.isEmpty { model.words.words = words }
        model.settings.interfaceLanguage = InterfaceLanguage(rawValue: AppLanguage.code) ?? .english
        model.settings.choseLook = true
        model.settings.finishedSetup = finished
        model.history.start()
        await model.meetings.open()
        await model.iCloud?.start()
        await model.history.waitUntilDone()
        return (model, cloud)
    }

    private static let words = [Word(written: "deploy", heard: ["ديبلوي"]), Word(written: "staging", heard: ["ستيجنج"]), Word(written: "سارة", heard: ["صارة"])]

    static func shootICloud(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let items = invented(days: 40, perDay: 3)
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            let suffix = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark")"
            func settings(_ title: String, _ model: AppModel, width: Double = 800) async {
                guard let iCloud = model.iCloud else { return }
                model.navigation.go(to: .settings)
                let page = PageFrame(model: model) {
                    PageView(title: "Settings") {
                        SectionTitle(Text(verbatim: "iCloud"))
                        ICloudSettings(model: model, iCloud: iCloud)
                    }
                }
                await save(page, width: width, height: 580, to: folder.appending(path: "settings-\(title)-\(suffix).png"))
            }
            let (server, keys) = (FakeICloud(), FakeSharedKeys())
            let (off, _) = await sharing(server, items: items)
            await settings("off", off)
            let (on, cloud) = await sharing(server, keys: keys, items: items, words: words, meetings: [meeting()])
            await on.iCloud?.turnOn(Set(CloudZone.allCases))
            await settings("on", on)
            await settings("on-narrow", on, width: 480)
            on.navigation.go(to: .settings)
            await save(
                MainView(model: on), width: 800, height: 1_900, to: folder.appending(path: "settings-whole-\(suffix).png"), prepare: on
            )
            let (key, _) = await sharing(server)
            await key.iCloud?.turnOn(Set(CloudZone.allCases))
            await settings("waiting-for-key", key)
            await cloud.setAccount(.signedOut)
            on.iCloud?.lookAgain(evenIfJustLooked: true)
            await on.iCloud?.waitUntilDone()
            await settings("signed-out", on)
            let (noKeychain, _) = await sharing(FakeICloud(), items: items, sharesKeychain: false)
            await noKeychain.iCloud?.turnOn(Set(CloudZone.allCases))
            await settings("keychain-off", noKeychain)
            let lost = FakeICloud()
            let (missing, _) = await sharing(lost, items: items, words: words)
            await missing.iCloud?.turnOn(Set(CloudZone.allCases))
            for zone in CloudZone.allCases { lost.lose(zone, .deleted) }
            missing.iCloud?.lookAgain(evenIfJustLooked: true)
            await missing.iCloud?.waitUntilDone()
            await settings("missing", missing)

            for width in [800.0, 480.0] {
                let size = width > 500 ? suffix : "\(suffix)-narrow"
                let (fresh, _) = await sharing(server, keys: keys, finished: false)
                await save(MainView(model: fresh), width: width, height: 700, to: folder.appending(path: "offer-\(size).png"))
                await fresh.iCloud?.turnOn(Set(CloudZone.allCases))
                await fresh.history.waitUntilDone()
                await save(MainView(model: fresh), width: width, height: 700, to: folder.appending(path: "offer-restored-\(size).png"))
            }
            let (again, _) = await sharing(server, keys: keys)
            await again.iCloud?.turnOn(Set(CloudZone.allCases))
            again.navigation.go(to: .meetings)
            again.navigation.meeting = again.meetings.all.first?.id
            await save(MainView(model: again), width: 860, height: 760, to: folder.appending(path: "meeting-restored-\(suffix).png"), prepare: again)
            again.navigation.go(to: .numbers)
            again.settings.numbersPeriod = .thirtyDays
            await save(MainView(model: again), width: 860, height: 1_240, to: folder.appending(path: "numbers-\(suffix).png"), prepare: again)
        }
    }
}
#endif
