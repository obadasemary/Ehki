import EhkiCore
import EhkiLibrary
@testable import EhkiSync
import Foundation
import Testing

struct TwoDevicesTests {
    private let server = FakeICloud()
    private let clock = Clock()
    private let keys = FakeSharedKeys()

    private func two(words: [Word] = [word("deploy", "ديبلوي"), word("staging", "ستيجنج")], count: Int = 3) async -> (Device, Device) {
        let first = Device(
            server, clock: clock, keys: keys, words: words, settings: ["language": .text("ar")],
            items: (0..<count).map { said("item \($0)", clock, daysAgo: Double($0)) }
        )
        await first.on()
        let second = Device(server, clock: clock, keys: keys)
        await second.on()
        return (first, second)
    }

    private func settle(_ devices: Device...) async {
        for _ in 0..<3 { for device in devices { await device.sync.refresh() } }
    }

    @Test func wordsAndSettingsGoBothWays() async {
        let (first, second) = await two()
        clock.pass(10)
        second.desk.edit { $0.insert(word("merge", "ميرج"), at: 0) }
        first.desk.set("language", .text("auto"))
        await settle(first, second)
        #expect(first.written == ["merge", "deploy", "staging"] && second.written == first.written)
        #expect(second.desk.settings["language"] == .text("auto"))
    }

    @Test func aDeletedWordIsDeletedEverywhereAndStaysDeleted() async {
        let (first, second) = await two()
        clock.pass(10)
        second.desk.edit { $0.removeFirst() }
        await settle(second, first)
        #expect(first.written == ["staging"])
        await first.relaunch()
        await settle(first, second)
        #expect(first.written == ["staging"] && second.written == ["staging"])
        let third = Device(server, clock: clock, keys: keys)
        await third.on()
        #expect(third.written == ["staging"])
    }

    @Test func aWordEditedOnBothKeepsTheLaterSpellingAndAllItWasHeardAs() async {
        let (first, second) = await two()
        await first.cloud.setOffline(true)
        await second.cloud.setOffline(true)
        clock.pass(10)
        first.desk.edit { $0[0] = Word(id: $0[0].id, written: "Deploy", heard: $0[0].heard + ["دبلوي"]) }
        clock.pass(10)
        second.desk.edit { $0[0] = Word(id: $0[0].id, written: "deploy!", heard: $0[0].heard + ["ديبلوى يا"]) }
        await second.cloud.setOffline(false)
        await second.sync.refresh()
        await first.cloud.setOffline(false)
        await settle(first, second)
        #expect(first.desk.words == second.desk.words)
        #expect(first.desk.words[0].written == "deploy!")
        #expect(Set(first.desk.words[0].heard) == ["ديبلوي", "دبلوي", "ديبلوى يا"])
    }

    @Test(arguments: [true, false])
    func theLaterOfDeletingAndEditingWins(deletesLast: Bool) async {
        let (first, second) = await two()
        await first.cloud.setOffline(true)
        await second.cloud.setOffline(true)
        clock.pass(10)
        let (early, late) = deletesLast ? (second, first) : (first, second)
        if deletesLast { early.desk.edit { $0[0].written = "Deploy" } } else { early.desk.edit { $0.removeFirst() } }
        clock.pass(10)
        if deletesLast { late.desk.edit { $0.removeFirst() } } else { late.desk.edit { $0[0].written = "Deploy" } }
        await first.cloud.setOffline(false)
        await second.cloud.setOffline(false)
        await settle(second, first)
        #expect(first.written == (deletesLast ? ["staging"] : ["Deploy", "staging"]))
        #expect(second.written == first.written)
    }

    @Test func theSameWordAddedOnTwoMacsIsKeptOnce() async {
        let first = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")])
        let second = Device(server, clock: clock, keys: keys, words: [word("Deploy", "دبلوي")])
        await first.on()
        await second.on()
        await settle(first, second)
        #expect(first.desk.words == second.desk.words)
        #expect(first.desk.words.count == 1)
        #expect(Set(first.desk.words.flatMap(\.heard)) == ["ديبلوي", "دبلوي"])
    }

    @Test func aDeviceAwayForMonthsDoesNotBringBackOldWords() async {
        let (first, second) = await two()
        await second.cloud.setOffline(true)
        clock.pass(10)
        first.desk.edit { $0.removeFirst() }
        await first.sync.refresh()
        clock.pass(80 * 86_400)
        await first.sync.refresh()
        await second.cloud.setOffline(false)
        await settle(second, first)
        #expect(first.written == ["staging"] && second.written == ["staging"])
    }

    @Test func oldMarksAreTidiedAway() async {
        let (first, second) = await two()
        clock.pass(10)
        first.desk.edit { $0.removeFirst() }
        let gone = said("gone", clock)
        await first.dictate(gone)
        await first.delete(gone)
        await settle(first, second)
        #expect(server.names(.history).contains("dictation-\(gone.id.uuidString)"))
        #expect(server.names(.shared).count { $0.hasPrefix("word-") } == 2)
        clock.pass(91 * 86_400)
        await settle(first, second)
        #expect(server.names(.shared).count { $0.hasPrefix("word-") } == 1)
        #expect(!server.names(.history).contains("dictation-\(gone.id.uuidString)"))
        #expect(first.written == ["staging"] && second.written == ["staging"])
        #expect(await first.texts().count == 3)
    }

    @Test func dictationsGoBothWaysAndADeletedOneGoesEverywhere() async throws {
        let (first, second) = await two()
        clock.pass(10)
        let hello = said("hello", clock)
        await second.dictate(hello)
        await first.sync.refresh()
        #expect(await first.texts().contains("hello"))
        clock.pass(10)
        await first.delete(hello)
        await settle(second, first)
        #expect(await first.texts().count == 3)
        #expect(await second.texts().count == 3)
        #expect(!(await second.texts().contains("hello")))
        let first4 = try await first.numbers()
        #expect(try await second.numbers() == first4)
    }

    @Test func deletingWhileAwayIsNotUndone() async {
        let (first, second) = await two()
        let item = await first.shelf.items.values.first!
        await first.cloud.setOffline(true)
        clock.pass(10)
        await first.delete(item)
        await first.relaunch()
        #expect(await first.texts().count == 2)
        await settle(first, second)
        #expect(await first.texts().count == 2)
        #expect(await second.texts().count == 2)
    }

    @Test func aLimitHereOnlyTrimsWhatIsInICloudNotOtherMacs() async {
        let (first, second) = await two(count: 10)
        #expect(await second.texts().count == 10)
        await second.sync.setLimit(days: 5, keepsNew: true, wasChosen: true)
        await settle(second)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } <= 5)
        await settle(first, second)
        #expect(await first.texts().count == 10)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } <= 5)
    }

    @Test func aFreshMacTakesTheLimitOfTheOthers() async {
        let first = Device(server, clock: clock, keys: keys, items: (0..<5).map { said("item \($0)", clock, daysAgo: Double($0)) })
        await first.sync.setLimit(days: 30, keepsNew: true, wasChosen: true)
        await first.on()
        let second = Device(server, clock: clock, keys: keys)
        await second.sync.setLimit(days: 7, keepsNew: true, wasChosen: false)
        await second.on()
        #expect(await second.shelf.adopted == 30)
        let third = Device(server, clock: clock, keys: keys)
        await third.sync.setLimit(days: 7, keepsNew: true, wasChosen: true)
        await third.on()
        #expect(await third.shelf.adopted == nil)
    }

    @Test func deletingAllHereLeavesTheOthersAlone() async throws {
        let (first, second) = await two()
        clock.pass(10)
        await first.deleteAll(everywhere: false)
        await settle(first, second)
        #expect(await first.texts().isEmpty)
        #expect(await second.texts().count == 3)
        await first.relaunch()
        #expect(await first.texts().isEmpty)
        clock.pass(10)
        await second.dictate(said("new", clock))
        await first.sync.refresh()
        #expect(await first.texts() == ["new"])
    }

    @Test func deletingAllEverywhereEmptiesTheOthersToo() async throws {
        let (first, second) = await two()
        await second.cloud.setOffline(true)
        clock.pass(10)
        await first.deleteAll(everywhere: true)
        clock.pass(10)
        await second.dictate(said("after", clock))
        await second.cloud.setOffline(false)
        await settle(second, first)
        #expect(await first.texts() == ["after"])
        #expect(await second.texts() == ["after"])
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 1)
        #expect(try await first.numbers() == 1)
        #expect(try await second.numbers() == 1)
        let third = Device(server, clock: clock, keys: keys)
        await third.on()
        #expect(await third.texts() == ["after"])
    }

    @Test func onlyNewHistoryIsSentWhenAsked() async {
        let mac = Device(server, clock: clock, keys: keys, items: [said("old", clock, daysAgo: 2)])
        await mac.on(sendsOld: false)
        clock.pass(10)
        await mac.dictate(said("new", clock))
        #expect(mac.status.history == .upToDate)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 1)
        #expect(await mac.texts().count == 2)
        await mac.sync.turnOn([.history], sendsOld: true)
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 2)
    }

    @Test(arguments: [true, false])
    func turningOffKeepsTheMacAndErasesOnlyWhenAsked(erases: Bool) async {
        let (first, _) = await two()
        await first.sync.turnOff(.history, erasing: erases)
        #expect(first.status.history == .off && first.status.shared == .upToDate)
        #expect(server.exists(.history) == !erases)
        #expect(await first.texts().count == 3)
        let count = server.names(.history).count
        await first.dictate(said("private", clock))
        #expect(server.names(.history).count == count)
    }

    @Test func anEraseThatCouldNotReachICloudIsDoneLater() async {
        let (first, second) = await two()
        await first.cloud.setOffline(true)
        await first.sync.turnOff(.history, erasing: true)
        #expect(first.status.isErasing == [.history] && server.exists(.history))
        await first.relaunch()
        #expect(first.status.isErasing.isEmpty && !server.exists(.history))
        await second.sync.refresh()
        #expect(second.status.history == .missingFromCloud)
        #expect(await second.texts().count == 3)
    }

    @Test func historyAloneSendsNoWordsAndWordsAloneNoHistory() async {
        let mac = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")], items: [said("one", clock)])
        await mac.on([.shared])
        #expect(!server.exists(.history) && server.exists(.shared))
        #expect(keys.all().isEmpty)
        let server = FakeICloud()
        let other = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")], items: [said("one", clock)])
        await other.on([.history])
        #expect(server.exists(.history) && !server.exists(.shared))
    }

    @Test func nothingHappensWhileBothAreOff() async {
        let mac = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")], items: [said("one", clock)])
        await mac.sync.start()
        mac.desk.edit { $0.removeAll() }
        await mac.dictate(said("two", clock))
        await mac.sync.refresh()
        #expect(!server.exists(.shared) && !server.exists(.history) && keys.all().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: mac.folder.path))
        #expect(mac.status.shared == .off && mac.status.history == .off)
    }

    @Test func aRecordFromANewerEhkiIsLeftAlone() async throws {
        let mac = Device(server, clock: clock, keys: keys, words: [word("deploy", "ديبلوي")])
        await mac.on()
        let name = server.names(.shared).first { $0.hasPrefix("word-") }!
        let newer = Data(#"{"version":9,"changed":900000000,"body":"e30="}"#.utf8)
        server.put(.shared, name, newer)
        let dictation = "dictation-\(UUID().uuidString)"
        server.put(.history, dictation, newer)
        await mac.sync.refresh()
        clock.pass(10)
        mac.desk.edit { $0[0].written = "Deploy" }
        await mac.sync.changed()
        #expect(server.content(.shared, name) == newer)
        #expect(server.content(.history, dictation) == newer)
        #expect(mac.written == ["Deploy"])
        #expect(await mac.texts().isEmpty)
    }

    @Test func numbersAreCountedOnceAfterAReinstall() async throws {
        let (first, _) = await two(count: 4)
        clock.pass(10)
        await first.dictate(said("five", clock))
        #expect(try await first.numbers() == 5)
        let again = Device(server, clock: clock, keys: keys)
        await again.on()
        #expect(try await again.numbers() == 5)
        clock.pass(10)
        await again.dictate(said("six", clock))
        #expect(try await again.numbers() == 6)
        await first.sync.refresh()
        #expect(try await first.numbers() == 6)
        await again.relaunch()
        await settle(again, first)
        #expect(try await again.numbers() == 6)
    }

    @Test func numbersStayWhenTheHistoryRunsOut() async throws {
        let mac = Device(server, clock: clock, keys: keys, items: (0..<4).map { said("item \($0)", clock, daysAgo: Double($0)) })
        await mac.on()
        await mac.sync.setLimit(days: 1, keepsNew: true, wasChosen: true)
        for item in await mac.shelf.items.values where item.date < clock.now - 86_400 { await mac.shelf.take(item.id) }
        await mac.relaunch()
        #expect(try await mac.numbers() == 4)
        let new = Device(server, clock: clock, keys: keys)
        await new.on([.shared])
        #expect(try await new.numbers() == 4)
    }
}
