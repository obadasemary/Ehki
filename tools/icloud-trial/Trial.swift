import EhkiCore
@testable import EhkiLibrary
@testable import EhkiSync
import Foundation

final class Mac: Sendable {
    let folder = URL.temporaryDirectory.appending(path: "ehki-trial-\(UUID().uuidString)")
    let keys: FakeSharedKeys
    let notes: SharedNotes
    let desk: Desk
    let shelf: Shelf
    let cabinet = Cabinet()
    let sync: Sync
    let last = Last()

    actor Last {
        var status = SyncStatus()
        func set(_ status: SyncStatus) { self.status = status }
    }

    init(_ container: String, keys: FakeSharedKeys, words: [Word] = [], settings: [String: SharedValue] = [:], items: [Dictation] = []) {
        self.keys = keys
        notes = SharedNotes(folder: folder) { .now }
        desk = Desk(notes, words: words, settings: settings)
        shelf = Shelf(items) { .now }
        sync = Sync(
            cloud: CloudKitCloud(container: container), notes: notes, keys: keys, sharesKeychain: { true }, app: desk, history: shelf,
            meetings: cabinet, folder: folder, pause: .seconds(5), now: { .now }
        ) { [last] status in await last.set(status) }
    }

    func on() async {
        await sync.start()
        await sync.turnOn(Set(CloudZone.allCases))
    }

    func has(_ part: SyncStatus.Part) async -> Bool {
        let status = await last.status
        return status.history == part && status.meetings == part
    }

    func isDone() async -> Bool {
        let shared = await last.status.shared == .upToDate
        return await has(.upToDate) && shared
    }
}

@main
struct Trial {
    static func check(_ name: String, within seconds: Double = 60, _ isTrue: () async -> Bool) async -> Bool {
        let start = Date.now
        while await !isTrue() {
            guard Date.now.timeIntervalSince(start) < seconds else {
                print("  NO  \(name)")
                return false
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        print("  ok  \(name), after \(String(format: "%.1f", Date.now.timeIntervalSince(start))) s")
        return true
    }

    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard let container = CloudRights.ofThisApp()?.container else { return print("No iCloud rights.") }
        let cloud = CloudKitCloud(container: container)
        func clean() async -> Bool {
            var isClean = true
            for zone in CloudZone.allCases {
                do { try await cloud.erase(zone) } catch {
                    isClean = false
                    print(error)
                }
            }
            return isClean
        }
        guard await clean() else { exit(1) }
        let isGood = await run(container)
        let isClean = await clean()
        print(isClean ? "  ok  the trial's own zones are deleted" : "  NO  the trial's own zones are still there")
        exit(isGood && isClean ? 0 : 1)
    }

    static func run(_ container: String) async -> Bool {
        let keys = FakeSharedKeys()
        let items = (0..<300).map { number in
            Dictation(
                date: .now - Double(number) * 3_600, text: "جملة \(number) for the trial", heard: "", appName: "Notes", appBundleID: nil,
                listener: .tinyASR, speakingTime: 2, waitingTime: 1
            )
        }
        let first = Mac(container, keys: keys, words: [Word(written: "deploy", heard: ["ديبلوي"])], settings: ["theme": .text("sand")], items: items)
        let long = UUID()
        await first.cabinet.put(.init(started: .now, text: "short"), UUID())
        await first.cabinet.put(.init(started: .now, text: String(repeating: "اجتماع طويل ", count: 40_000)), long)
        await first.on()
        guard await check("300 dictations and 2 meetings went up", { await first.isDone() }) else { return false }

        let second = Mac(container, keys: keys)
        await second.on()
        let texts = Set(items.map(\.text))
        guard await check("an empty Mac got every dictation back", { await Set(second.shelf.items.values.map(\.text)) == texts }),
              await check("both meetings, the long one too", {
                  let (mine, theirs) = (await first.cabinet.items.mapValues(\.text), await second.cabinet.items.mapValues(\.text))
                  return mine == theirs
              }),
              await check("the word and the theme", { second.desk.words.map(\.written) == ["deploy"] && second.desk.settings["theme"] == .text("sand") }),
              await check("the numbers", { second.notes.totals?.days.values.reduce(0) { $0 + $1.dictations } == 300 }),
              await check("and it is up to date", { await second.isDone() })
        else { return false }

        let gone = items[7]
        await first.sync.willDelete(gone.id)
        await first.shelf.take(gone.id)
        await first.sync.deleted([gone])
        await first.sync.changed()
        await second.sync.refresh()
        guard await check("a dictation deleted on one went from the other", {
            await second.sync.refresh()
            return await second.shelf.items[gone.id] == nil
        }) else { return false }

        let late = FakeSharedKeys()
        let third = Mac(container, keys: late)
        await third.on()
        guard await check("a Mac without the key waits for it", { await third.has(.waitingForKey) }) else { return false }
        for key in keys.all() { late.add(key) }
        guard await check("and gets everything when the key arrives", {
            let count = await third.shelf.items.count
            let isDone = await third.isDone()
            return count == 299 && isDone
        }) else { return false }
        for mac in [first, second, third] {
            await mac.sync.stop()
            try? FileManager.default.removeItem(at: mac.folder)
        }
        return true
    }
}
