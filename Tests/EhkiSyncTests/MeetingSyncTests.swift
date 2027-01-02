import EhkiLibrary
@testable import EhkiSync
import Foundation
import Testing

struct MeetingSyncTests {
    private let server = FakeICloud()
    private let clock = Clock()
    private let keys = FakeSharedKeys()
    private let id = UUID()

    private func mac(_ zones: Set<CloudZone> = [.meetings], keys: FakeSharedKeys? = nil, batch: Int = 250, meetings: Int = 0) async -> Device {
        let mac = Device(server, clock: clock, keys: keys ?? self.keys, batch: batch)
        for index in 0..<meetings { await mac.cabinet.put(.init(started: clock.now - Double(index) * 3_600, text: "old \(index)"), UUID()) }
        await mac.on(zones)
        return mac
    }

    private func settle(_ devices: Device...) async {
        for _ in 0..<3 { for device in devices { await device.sync.refresh() } }
    }

    private func marks() -> Int {
        server.names(.meetings).count { server.content(.meetings, $0).flatMap(Envelope.init)?.isDeleted == true }
    }

    @Test func aFreshInstallGetsItsMeetingsBackWithoutTheSound() async {
        let old = await mac(meetings: 5)
        await old.write("new", id)
        #expect(old.status.meetings == .upToDate && server.names(.meetings).count == 6)
        let new = await mac()
        let all = await old.meetings()
        #expect(await new.meetings() == all)
        #expect(new.status.meetings == .upToDate && new.status.restoredMeetings == 6)
        #expect(await new.cabinet.items.values.allSatisfy { !$0.hasSound })
        #expect(await old.cabinet.items.values.allSatisfy(\.hasSound))
        #expect(marks() == 0)
    }

    @Test func itHasItsOwnSwitch() async {
        let first = await mac([.shared, .history], meetings: 2)
        #expect(!server.exists(.meetings) && first.status.meetings == .off)
        let second = await mac([.meetings], meetings: 1)
        #expect(server.names(.meetings).count == 1 && second.status.history == .off)
        #expect(await first.meetings().count == 2)
    }

    @Test func onlyNewMeetingsCanBeSent() async {
        let mac = Device(server, clock: clock, keys: keys)
        await mac.cabinet.put(.init(started: clock.now - 60, text: "old"), UUID())
        await mac.on([.meetings], sendsOld: false)
        clock.pass(10)
        await mac.write("new", id)
        #expect(server.names(.meetings) == ["meeting-\(id.uuidString)"])
    }

    @Test func theTextInICloudIsSealed() async {
        _ = await mac(meetings: 2)
        for name in server.names(.meetings) {
            let content = server.content(.meetings, name) ?? Data()
            let inside = Envelope(content)?.body ?? Data()
            #expect(!String(decoding: content, as: UTF8.self).contains("old") && !String(decoding: inside, as: UTF8.self).contains("old"))
            let sealed = try? JSONDecoder().decode(HistoryBook.Sealed.self, from: inside)
            #expect(sealed.flatMap { keys.all()[0].open($0.sealed, as: name) } != nil)
            #expect(sealed.flatMap { keys.all()[0].open($0.sealed, as: "meeting-other") } == nil)
        }
    }

    @Test func aMeetingIsSentOnlyWhenFinished() async {
        let mac = await mac()
        await mac.write("half", id, isFinished: false)
        await mac.sync.refresh()
        #expect(server.names(.meetings).isEmpty && mac.status.meetings == .upToDate)
        await mac.write("whole", id)
        #expect(server.names(.meetings).count == 1)
    }

    @Test func writingAgainLeavesTheGoodCopyUntilItIsDone() async {
        let first = await mac()
        await first.write("good", id)
        let second = await mac()
        clock.pass(10)
        await first.write("half", id, isFinished: false)
        await settle(first, second)
        #expect(await second.meetings() == ["good"])
        clock.pass(10)
        await second.write("renamed there", id)
        await settle(first, second)
        #expect(await first.meetings() == ["half"])
        clock.pass(10)
        await first.write("better", id)
        await settle(first, second)
        #expect(await first.meetings() == ["better"])
        #expect(await second.meetings() == ["better"])
    }

    @Test func notesAndNamesReachTheOtherMacAndItsSoundStays() async {
        let first = await mac()
        await first.write("text", id)
        let second = await mac()
        clock.pass(10)
        await second.write("text and notes", id)
        await settle(first, second)
        #expect(await first.cabinet.items[id]?.text == "text and notes")
        #expect(await first.cabinet.items[id]?.hasSound == true)
        #expect(await second.cabinet.items[id]?.hasSound == false)
    }

    @Test func theLaterOfTwoOfflineChangesWins() async {
        let first = await mac()
        await first.write("text", id)
        let second = await mac()
        await first.cloud.setOffline(true)
        await second.cloud.setOffline(true)
        clock.pass(10)
        await first.write("earlier", id)
        clock.pass(10)
        await second.write("later", id)
        await second.cloud.setOffline(false)
        await second.sync.refresh()
        await first.cloud.setOffline(false)
        await settle(first, second)
        #expect(await first.meetings() == ["later"])
        #expect(await second.meetings() == ["later"])
        #expect(first.status.meetings == .upToDate && second.status.meetings == .upToDate)
    }

    @Test(arguments: [true, false])
    func aDeletionWinsOverAChange(changeIsLater: Bool) async {
        let first = await mac()
        await first.write("text", id)
        let second = await mac()
        await first.cloud.setOffline(true)
        await second.cloud.setOffline(true)
        clock.pass(10)
        if changeIsLater { await first.deleteMeeting(id) } else { await second.write("changed", id) }
        clock.pass(10)
        if changeIsLater { await second.write("changed", id) } else { await first.deleteMeeting(id) }
        await second.cloud.setOffline(false)
        await second.sync.refresh()
        await first.cloud.setOffline(false)
        await settle(first, second, first)
        #expect(await first.meetings().isEmpty)
        #expect(await second.meetings().isEmpty)
        #expect(marks() == 1)
        let third = await mac()
        #expect(await third.meetings().isEmpty)
    }

    @Test func aDeletionWhileBothAreOnlineArrives() async {
        let first = await mac(meetings: 2)
        let second = await mac()
        clock.pass(10)
        let one = await second.cabinet.items.keys.first!
        await second.deleteMeeting(one)
        await settle(first, second)
        #expect(await first.cabinet.items[one] == nil)
        #expect(await first.meetings().count == 1)
    }

    @Test func anEmptyOrLockedMacDeletesNothing() async {
        let mac = await mac(meetings: 4)
        await mac.cabinet.set(locked: true)
        await mac.sync.refresh()
        #expect(server.names(.meetings).count == 4 && marks() == 0)
        await mac.cabinet.set(locked: false)
        await mac.cabinet.empty()
        await mac.relaunch()
        #expect(await mac.meetings().count == 4)
        #expect(server.names(.meetings).count == 4 && marks() == 0)
    }

    @Test func whatArrivesWhileLockedIsNotLost() async {
        _ = await mac(meetings: 3)
        let new = Device(server, clock: clock, keys: keys)
        await new.cabinet.set(locked: true)
        await new.on([.meetings])
        #expect(new.status.meetings == .waiting)
        await new.cabinet.set(locked: false)
        await new.sync.refresh()
        #expect(await new.meetings().count == 3)
        #expect(new.status.meetings == .upToDate)
    }

    @Test(arguments: [FakeCloud.Moment.beforeStoring, .beforeToken])
    func aCrashHalfwayThroughRestoringLosesNothing(moment: FakeCloud.Moment) async {
        _ = await mac(meetings: 9)
        let new = Device(server, clock: clock, keys: keys, batch: 2)
        await new.cloud.die(at: moment)
        await new.on([.meetings])
        #expect(server.names(.meetings).count == 9)
        await new.relaunch()
        #expect(await new.meetings().count == 9)
        #expect(server.names(.meetings).count == 9 && marks() == 0)
    }

    @Test func aCrashHalfwayThroughSendingSendsTheRest() async {
        let mac = Device(server, clock: clock, keys: keys, batch: 2)
        for index in 0..<7 { await mac.cabinet.put(.init(started: clock.now, text: "\(index)"), UUID()) }
        await mac.cloud.die(at: .afterSaving)
        await mac.on([.meetings])
        #expect(server.names(.meetings).count == 2)
        await mac.relaunch()
        #expect(server.names(.meetings).count == 7 && mac.status.meetings == .upToDate)
        #expect(await mac.meetings().count == 7)
    }

    @Test func aChangeThatWasNeverNotedIsStillSent() async {
        let mac = await mac()
        await mac.write("text", id)
        await mac.cabinet.put(.init(started: clock.now, text: "saved, then a crash"), id)
        clock.pass(10)
        await mac.relaunch()
        let other = await self.mac()
        #expect(await other.meetings() == ["saved, then a crash"])
    }

    @Test func aKeyThatComesLateOpensTheMeetings() async {
        _ = await mac(meetings: 3)
        let mine = FakeSharedKeys()
        let new = await mac(keys: mine)
        #expect(new.status.meetings == .waitingForKey && mine.all().isEmpty)
        #expect(await new.meetings().isEmpty)
        clock.pass(10)
        await new.write("meanwhile", id)
        #expect(server.names(.meetings).count == 3)
        for key in keys.all() { mine.add(key) }
        await new.sync.refresh()
        #expect(await new.meetings().count == 4)
        #expect(server.names(.meetings).count == 4 && new.status.meetings == .upToDate)
    }

    @Test func withICloudKeychainOffNothingIsSent() async {
        let mac = Device(server, clock: clock, keys: keys)
        await mac.cabinet.put(.init(started: clock.now, text: "text"), id)
        mac.keychain.set(false)
        await mac.on([.meetings])
        #expect(mac.status.meetings == .keychainOff && server.names(.meetings).isEmpty)
    }

    @Test func damagedAndNewerRecordsAreLeftAlone() async throws {
        let first = await mac(meetings: 2)
        let names = server.names(.meetings).sorted()
        var newer = Envelope(changed: clock.now, body: Data("new kind".utf8))
        newer.version = Envelope.newest + 1
        let strange = try Plain.encode(HistoryBook.Sealed(key: keys.all()[0].id, sealed: keys.all()[0].seal(Data("{}".utf8), as: names[1])))
        server.put(.meetings, names[0], newer.data)
        server.put(.meetings, names[1], Envelope(changed: clock.now + 5, body: strange).data)
        let second = await mac()
        #expect(await second.meetings().isEmpty)
        await settle(first, second)
        #expect(await first.meetings().count == 2)
        #expect(server.content(.meetings, names[0]) == newer.data)
        #expect(server.content(.meetings, names[1]) == Envelope(changed: clock.now + 5, body: strange).data)
    }

    @Test func aLostCopyAsksAndErasingStaysInItsZone() async {
        let mac = await mac([.shared, .history, .meetings], meetings: 2)
        server.lose(.meetings, .deleted)
        await mac.sync.refresh()
        #expect(mac.status.meetings == .missingFromCloud && mac.status.history == .upToDate)
        #expect(await mac.meetings().count == 2)
        await mac.sync.sendAgain(.meetings)
        #expect(server.names(.meetings).count == 2 && mac.status.meetings == .upToDate)
        await mac.sync.turnOff(.meetings, erasing: true)
        #expect(!server.exists(.meetings) && server.exists(.history))
        #expect(await mac.meetings().count == 2)
    }

    @Test func deletingTheHistoryEverywhereKeepsTheMeetings() async {
        let mac = await mac([.history, .meetings], meetings: 2)
        await mac.dictate(said("one", clock))
        await mac.deleteAll(everywhere: true)
        await mac.sync.setLimit(days: 1, keepsNew: true, wasChosen: true)
        clock.pass(40 * 86_400)
        await mac.sync.refresh()
        #expect(server.names(.meetings).count == 2)
        #expect(await mac.meetings().count == 2)
    }

    @Test func anotherAccountGetsNothing() async {
        let mac = await mac(meetings: 2)
        await mac.cloud.setAccount(.ready("someone else"))
        await mac.write("new", id)
        #expect(mac.status.meetings == .off && mac.status.wasOtherAccount)
        #expect(server.names(.meetings).count == 2)
    }
}
