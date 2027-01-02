import EhkiCore
import EhkiLibrary
@testable import EhkiSync
import Foundation
import Testing

struct HistoryKeyTests {
    private let server = FakeICloud()
    private let clock = Clock()

    private func sent(_ keys: FakeSharedKeys, _ count: Int = 3) async -> Device {
        let mac = Device(server, clock: clock, keys: keys, items: (0..<count).map { said("item \($0)", clock, daysAgo: Double($0)) })
        await mac.on()
        return mac
    }

    private var dictations: Int { server.names(.history).count { $0.hasPrefix("dictation-") } }

    @Test func theTextInICloudIsSealed() async {
        _ = await sent(FakeSharedKeys())
        for name in server.names(.history) {
            let content = server.content(.history, name) ?? Data()
            let inside = (try? JSONDecoder().decode(Envelope.self, from: content))?.body ?? Data()
            #expect(!String(decoding: content, as: UTF8.self).contains("item") && !String(decoding: inside, as: UTF8.self).contains("item"))
        }
    }

    @Test func aKeyThatComesLateOpensEverything() async {
        let keys = FakeSharedKeys()
        _ = await sent(keys)
        let before = server.names(.history).map { server.content(.history, $0) }.count
        let mine = FakeSharedKeys()
        let new = Device(server, clock: clock, keys: mine)
        await new.on()
        #expect(new.status.history == .waitingForKey)
        #expect(await new.texts().isEmpty)
        clock.pass(10)
        await new.dictate(said("meanwhile", clock))
        #expect(mine.all().isEmpty)
        #expect(dictations == 3 && before >= 3)
        await new.relaunch()
        #expect(new.status.history == .waitingForKey && mine.all().isEmpty)
        for key in keys.all() { mine.add(key) }
        await new.sync.refresh()
        #expect(new.status.history == .upToDate)
        #expect(await new.texts().count == 4)
        #expect(dictations == 4)
    }

    @Test func twoKeysMadeAtOnceAreBothRead() async {
        let (a, b) = (FakeSharedKeys(), FakeSharedKeys())
        let first = Device(server, clock: clock, keys: a, items: [said("first", clock)])
        let second = Device(FakeICloud(), clock: clock, keys: b, items: [said("second", clock)])
        await first.on()
        await second.on()
        for name in second.server.names(.history) { server.put(.history, name, second.server.content(.history, name)!) }
        await first.sync.refresh()
        #expect(first.status.history == .waitingForKey)
        for key in b.all() { a.add(key) }
        await first.sync.refresh()
        #expect(await first.texts() == ["first", "second"])
        #expect(first.status.history == .upToDate)
        #expect(a.all().count == 2)
    }

    @Test func withICloudKeychainOffNothingOfTheHistoryIsSent() async {
        let keys = FakeSharedKeys()
        let mac = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")], items: [said("one", clock)])
        mac.keychain.set(false)
        await mac.on()
        #expect(mac.status.history == .keychainOff && mac.status.shared == .upToDate)
        #expect(dictations == 0 && keys.all().isEmpty)
        mac.keychain.set(true)
        await mac.sync.refresh()
        #expect(mac.status.history == .upToDate && dictations == 1)
    }

    @Test func anUnknownKeychainSwitchDoesNotStopIt() async {
        let mac = Device(server, clock: clock, items: [said("one", clock)])
        mac.keychain.set(nil)
        await mac.on()
        #expect(mac.status.history == .upToDate && dictations == 1)
    }

    @Test func goingOnWithoutTheOldKeyKeepsTheClosedRecords() async {
        let old = FakeSharedKeys()
        _ = await sent(old)
        let closed = Dictionary(uniqueKeysWithValues: server.names(.history).filter { $0.hasPrefix("dictation-") }.map { ($0, server.content(.history, $0)) })
        let mine = FakeSharedKeys()
        let new = Device(server, clock: clock, keys: mine)
        await new.on()
        await new.sync.goOnWithoutKey()
        clock.pass(10)
        await new.dictate(said("new", clock))
        #expect(new.status.history == .upToDate)
        #expect(mine.all().count == 1 && dictations == 4)
        for (name, content) in closed { #expect(server.content(.history, name) == content) }
        for key in old.all() { mine.add(key) }
        await new.sync.refresh()
        #expect(await new.texts().count == 4)
    }

    @Test func aMacThatLostTheKeySealsItsOwnHistoryAgain() async {
        let first = await sent(FakeSharedKeys())
        let empty = FakeSharedKeys()
        let same = Device(server, clock: clock, keys: empty, items: Array(await first.shelf.items.values))
        await same.on()
        #expect(same.status.history == .waitingForKey)
        #expect(await same.texts().count == 3)
        await same.sync.goOnWithoutKey()
        #expect(same.status.history == .upToDate)
        let third = Device(server, clock: clock, keys: empty)
        await third.on()
        #expect(await third.texts().count == 3)
    }

    @Test func aDamagedRecordHurtsNothingElse() async {
        let keys = FakeSharedKeys()
        _ = await sent(keys)
        let name = server.names(.history).first { $0.hasPrefix("dictation-") }!
        server.put(.history, name, Data("broken".utf8))
        let new = Device(server, clock: clock, keys: keys)
        await new.on()
        #expect(await new.texts().count == 2)
        #expect(server.content(.history, name) == Data("broken".utf8))
    }
}
