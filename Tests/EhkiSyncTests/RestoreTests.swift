import EhkiCore
import EhkiLibrary
@testable import EhkiSync
import Foundation
import Testing

struct RestoreTests {
    private let server = FakeICloud()
    private let clock = Clock()
    private let keys = FakeSharedKeys()

    private func full(_ count: Int = 3) async -> Device {
        let mac = Device(
            server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي"), word("staging", "ستيجنج")],
            settings: ["language": .text("ar"), "typingSpeed": .number(55)], items: (0..<count).map { said("item \($0)", clock, daysAgo: Double($0)) }
        )
        await mac.on()
        return mac
    }

    @Test func aFreshInstallGetsEverythingBack() async throws {
        let old = await full()
        #expect(old.status.shared == .upToDate && old.status.history == .upToDate)
        let new = Device(server, clock: clock, keys: keys)
        await new.on()
        #expect(new.written == ["deploy", "staging"])
        #expect(new.desk.settings == ["language": .text("ar"), "typingSpeed": .number(55)])
        #expect(await new.texts() == ["item 0", "item 1", "item 2"])
        #expect(try await new.numbers() == 3)
        #expect(new.status.restoredWords == 2 && new.status.restoredDictations == 3)
        #expect(new.status.shared == .upToDate && new.status.history == .upToDate)
    }

    @Test func anEmptyMacNeverEmptiesICloud() async throws {
        let old = await full()
        let before = (server.names(.shared), server.names(.history))
        let new = Device(server, clock: clock, keys: keys)
        await new.on()
        #expect(server.names(.shared).isSuperset(of: before.0) && server.names(.history).isSuperset(of: before.1))
        await old.sync.refresh()
        #expect(old.written == ["deploy", "staging"])
        #expect(await old.texts().count == 3)
    }

    @Test func aLostWordsFileIsFilledAgain() async {
        let mac = await full()
        await mac.relaunch(words: [])
        #expect(mac.written == ["deploy", "staging"])
        let other = Device(server, clock: clock, keys: keys)
        await other.on()
        #expect(other.written == ["deploy", "staging"])
    }

    @Test func aLostLibraryIsFilledAgain() async {
        let mac = await full()
        await mac.shelf.empty()
        await mac.relaunch()
        #expect(await mac.texts().count == 3)
        await mac.shelf.empty()
        await mac.sync.refresh()
        #expect(await mac.texts().count == 3)
    }

    @Test func resetSettingsComeBack() async {
        let mac = await full()
        await mac.relaunch(settings: [:])
        #expect(mac.desk.settings == ["language": .text("ar"), "typingSpeed": .number(55)])
    }

    @Test(arguments: ["shared", "history", "state"], [true, false])
    func aLostOrDamagedSyncFileLosesNothing(name: String, damaged: Bool) async throws {
        let mac = await full()
        let file = mac.folder.appending(path: name + ".json")
        if damaged { try Data("not json".utf8).write(to: file) } else { try FileManager.default.removeItem(at: file) }
        await mac.relaunch()
        if name == "state" { await mac.sync.turnOn([.shared, .history]) }
        #expect(mac.written == ["deploy", "staging"])
        #expect(await mac.texts().count == 3)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 3)
        #expect(try await mac.numbers() == 3)
        #expect(mac.status.shared == .upToDate && mac.status.history == .upToDate)
    }

    @Test(arguments: [FakeCloud.Moment.beforeStoring, .beforeToken], [0, 1, 2])
    func aCrashWhileRestoringIsFinishedLater(moment: FakeCloud.Moment, waits: Int) async throws {
        _ = await full(25)
        let new = Device(server, clock: clock, keys: keys, batch: 4)
        await new.sync.start()
        if waits > 0 { await new.cloud.setOffline(waits == 1) }
        await new.cloud.die(at: moment)
        await new.sync.turnOn([.shared, .history])
        #expect(new.status.history == .waiting)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 25)
        await new.relaunch(batch: 4)
        #expect(await new.texts().count == 25)
        #expect(new.written == ["deploy", "staging"])
        #expect(try await new.numbers() == 25)
        #expect(new.status.history == .upToDate)
    }

    @Test func aCrashWhileSendingIsFinishedLater() async throws {
        let mac = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")], items: (0..<25).map { said("item \($0)", clock) }, batch: 4)
        await mac.sync.start()
        await mac.cloud.die(at: .afterSaving)
        await mac.sync.turnOn([.shared, .history])
        #expect(mac.status.history == .waiting)
        await mac.relaunch(batch: 4)
        #expect(mac.status.history == .upToDate && mac.status.shared == .upToDate)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 25)
        #expect(await mac.texts().count == 25)
        #expect(mac.written == ["deploy"])
    }

    @Test func nothingIsSentBeforeAFullLook() async {
        _ = await full()
        let new = Device(server, clock: clock, keys: keys, words: [word("mine", "ماين")], items: [said("mine", clock)])
        await new.cloud.setOffline(true)
        await new.on()
        #expect(new.status.shared == .waiting && new.status.history == .waiting)
        await new.sync.changed()
        #expect(await new.cloud.sends == 0)
        await new.cloud.setOffline(false)
        await new.sync.refresh()
        #expect(Set(new.written) == ["mine", "deploy", "staging"])
        #expect(await new.texts().count == 4)
    }

    @Test func aLockedLibraryStopsNeitherWordsNorLaterHistory() async {
        _ = await full()
        let new = Device(server, clock: clock, keys: keys)
        await new.shelf.set(locked: true)
        await new.on()
        #expect(new.written == ["deploy", "staging"])
        #expect(new.status.shared == .upToDate && new.status.history == .waiting)
        await new.sync.refresh()
        await new.shelf.set(locked: false)
        await new.sync.refresh()
        #expect(await new.texts().count == 3)
        #expect(new.status.history == .upToDate)
    }

    @Test(arguments: CloudZone.allCases)
    func iCloudDataDeletedByThePersonIsAskedAbout(zone: CloudZone) async {
        let mac = await full()
        await mac.write("a meeting")
        server.lose(zone, .deleted)
        await mac.sync.refresh()
        #expect(mac.status.part(zone) == .missingFromCloud)
        #expect(mac.written == ["deploy", "staging"])
        #expect(await mac.texts().count == 3)
        #expect(!server.exists(zone))
        await mac.relaunch()
        #expect(mac.status.part(zone) == .missingFromCloud && !server.exists(zone))
        await mac.sync.sendAgain(zone)
        #expect(mac.status.part(zone) == .upToDate)
        let new = Device(server, clock: clock, keys: keys)
        await new.on()
        #expect(new.written.count == 2)
        #expect(await new.texts().count == 3)
        #expect(await new.meetings() == ["a meeting"])
    }

    @Test(arguments: CloudZone.allCases)
    func resetKeysRebuildTheCopyByThemselves(zone: CloudZone) async throws {
        let mac = await full()
        await mac.write("a meeting")
        server.lose(zone, .keysReset)
        await mac.sync.refresh()
        for _ in 0..<200 where !server.exists(zone) { try await Task.sleep(for: .milliseconds(5)) }
        await mac.sync.refresh()
        #expect(mac.status.part(zone) == .upToDate)
        let new = Device(server, clock: clock, keys: keys)
        await new.on()
        #expect(new.written.count == 2)
        #expect(await new.texts().count == 3)
        #expect(await new.meetings() == ["a meeting"])
    }

    @Test func aRecordMissingFromICloudIsSentAgain() async throws {
        let mac = await full()
        for name in server.names(.history) { server.takeAway(.history, name) }
        for name in server.names(.shared) { server.takeAway(.shared, name) }
        await mac.sync.refresh()
        for _ in 0..<200 where server.names(.shared).isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        await mac.sync.refresh()
        #expect(mac.written == ["deploy", "staging"])
        #expect(await mac.texts().count == 3)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 3)
        #expect(server.names(.shared).count { $0.hasPrefix("word-") } == 2)
    }

    @Test func signingOutKeepsEverythingAndSigningInGoesOn() async {
        let mac = await full()
        await mac.cloud.setAccount(.signedOut)
        await mac.sync.refresh()
        #expect(mac.status.shared == .signedOut && mac.status.history == .signedOut)
        mac.desk.edit { $0.append(word("later", "ليتر")) }
        await mac.sync.changed()
        #expect(mac.written.count == 3)
        await mac.cloud.setAccount(.ready("someone"))
        await mac.sync.refresh()
        #expect(mac.status.shared == .upToDate)
        #expect(server.names(.shared).count { $0.hasPrefix("word-") } == 3)
    }

    @Test func anotherAccountGetsNothingByItself() async {
        let mac = await full()
        let words = server.names(.shared).count
        await mac.cloud.setAccount(.ready("another"))
        mac.desk.edit { $0.append(word("private", "برايفت")) }
        await mac.sync.refresh()
        #expect(mac.status.shared == .off && mac.status.history == .off && mac.status.wasOtherAccount)
        #expect(server.names(.shared).count == words)
        #expect(mac.written.count == 3)
        #expect(await mac.texts().count == 3)
    }

    @Test func aFullICloudIsToldAndTriedAgain() async {
        server.setFull(true)
        let mac = await full()
        #expect(mac.status.shared == .full && mac.status.history == .full)
        server.setFull(false)
        await mac.sync.refresh()
        #expect(mac.status.shared == .upToDate && mac.status.history == .upToDate)
    }
}
