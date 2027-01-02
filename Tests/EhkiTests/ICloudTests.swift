import CryptoKit
@testable import Ehki
@testable import EhkiCore
import EhkiLibrary
@testable import EhkiMeetings
@testable import EhkiSync
import Foundation
import Testing

@MainActor
final class ICloudTests {
    private let server = FakeICloud()
    private let keys = FakeSharedKeys()
    private var suites: [String] = []
    private let root = URL.temporaryDirectory.appending(path: "ehki-icloud-\(UUID().uuidString)")

    isolated deinit {
        try? FileManager.default.removeItem(at: root)
        for name in suites {
            UserDefaults.standard.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(name).plist"))
        }
    }

    private func mac(_ name: String, hasRights: Bool = true, _ prepare: (UserDefaults) -> Void = { _ in }) async -> AppModel {
        let suite = "ehki.tests.\(name).\(root.lastPathComponent)"
        if !suites.contains(suite) { suites.append(suite) }
        let defaults = UserDefaults(suiteName: suite)!
        prepare(defaults)
        let folder = root.appending(path: name)
        let keyFile = root.appending(path: name + ".key")
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: keyFile.path) {
            try? SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.write(to: keyFile)
        }
        let key = SymmetricKey(data: (try? Data(contentsOf: keyFile)) ?? Data(count: 32))
        var place = Place(
            folder: folder, defaults: defaults, listensToKeys: false, openLibrary: { try EncryptedLibrary(folder: folder.appending(path: "Library"), key: key) },
            setLibraryAside: {}, canListen: { false }, canType: { false }, microphones: { [] }, defaultMicrophone: { nil },
            makeRecorder: { _, _ in NoMicrophone() }, makeMeter: { _, _ in NoMicrophone() }
        )
        if hasRights { place.iCloud = ICloudParts(cloud: FakeCloud(server), keys: keys, sharesKeychain: { true }) }
        let meetings = folder.appending(path: "Meetings")
        place.openMeetings = { try MeetingStore(folder: meetings, key: key) }
        let model = AppModel(place: place)
        model.history.start()
        await model.meetings.open()
        await model.iCloud?.start()
        await model.history.waitUntilDone()
        return model
    }

    private func say(_ text: String, on model: AppModel, daysAgo: Double = 0) async {
        model.save(WrittenDictation(
            text: text, heard: text, spoken: nil, listener: .tinyASR, date: .now - daysAgo * 86_400, appName: "Notes", appBundleID: nil, speakingTime: 2,
            waitingTime: 1
        ))
        await settle(model)
    }

    private func settle(_ models: AppModel...) async {
        for _ in 0..<3 {
            for model in models {
                await model.history.waitUntilDone()
                model.iCloud?.lookAgain(evenIfJustLooked: true)
                await model.iCloud?.waitUntilDone()
                await model.history.waitUntilDone()
            }
        }
    }

    private func counted(_ model: AppModel) -> Int { (model.iCloud?.tallies() ?? model.history.tallies).reduce(0) { $0 + $1.dictations } }

    @Test func afterDeletingEverythingAFreshInstallGetsItBack() async {
        let old = await mac("old")
        old.remember("staging", heard: ["ستيجنج"])
        old.remember("deploy", heard: ["ديبلوي"])
        old.settings.language = .arabic
        old.settings.typingSpeed = 65
        old.settings.theme = ThemeName.allCases.last!
        old.settings.set(.design, on: true)
        old.keepHistory(.year)
        await say("صباح الخير", on: old)
        await say("old one", on: old, daysAgo: 3)
        await old.iCloud?.turnOn([.shared, .history])
        await settle(old)
        await say("after", on: old)
        #expect(old.iCloud?.status.shared == .upToDate && old.iCloud?.status.history == .upToDate)
        await old.iCloud?.finish()

        let new = await mac("new")
        #expect(new.words.words.isEmpty && new.iCloud?.isOn == false)
        await new.iCloud?.turnOn([.shared, .history])
        await settle(new)
        #expect(new.words.words.map(\.written) == old.words.words.map(\.written))
        #expect(new.settings.language == .arabic && new.settings.typingSpeed == 65 && new.settings.theme == old.settings.theme)
        #expect(new.settings.packs == old.settings.packs)
        #expect(new.settings.historyLimit == .year && new.history.limit == .year)
        #expect(new.history.found.map(\.text) == ["after", "صباح الخير", "old one"])
        #expect(counted(new) == 3)
        #expect(new.iCloud?.status.restoredWords == 2 && new.iCloud?.status.restoredDictations == 3)
        #expect(new.currentCleanup().clean("بص على الستيجنج") == "بص على الـ staging")
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 3)
    }

    @Test func whatChangesHereReachesTheOtherMac() async throws {
        let (first, second) = (await mac("first"), await mac("second"))
        await first.iCloud?.turnOn([.shared, .history])
        await second.iCloud?.turnOn([.shared, .history])
        await say("one", on: first)
        first.remember("staging", heard: ["ستيجنج"])
        second.settings.writesEnglish = false
        await settle(first, second, first)
        #expect(second.history.found.map(\.text) == ["one"] && second.words.words.map(\.written) == ["staging"])
        #expect(!first.settings.writesEnglish)
        var fixed = try #require(second.history.latest)
        fixed.text = "one, fixed"
        second.history.update(fixed)
        await settle(second, first)
        #expect(first.history.found.map(\.text) == ["one, fixed"])
        first.history.delete(try #require(first.history.latest))
        first.words.words = []
        await settle(first, second)
        #expect(second.history.found.isEmpty && second.words.words.isEmpty)
        #expect(counted(first) == 0 && counted(second) == 0)
    }

    @Test func deletingAllCanStayHereOrGoEverywhere() async {
        let (first, second) = (await mac("first"), await mac("second"))
        await say("one", on: first)
        await first.iCloud?.turnOn([.shared, .history])
        await second.iCloud?.turnOn([.shared, .history])
        first.history.deleteAll()
        await settle(first, second, first)
        #expect(first.history.found.isEmpty && second.history.found.map(\.text) == ["one"])
        second.history.deleteAll(everywhere: true)
        await settle(second, first)
        #expect(second.history.found.isEmpty && counted(first) == 0 && counted(second) == 0)
        #expect(server.names(.history).allSatisfy { !$0.hasPrefix("dictation-") })
    }

    @Test func restartingKeepsTheSwitchesAndSendsWhatWasLeft() async {
        let first = await mac("mac")
        await first.iCloud?.turnOn([.shared, .history])
        await first.iCloud?.finish()
        first.remember("late", heard: ["ليت"])
        await say("late", on: first)
        let again = await mac("mac")
        await settle(again)
        #expect(again.iCloud?.status.shared == .upToDate && again.iCloud?.status.history == .upToDate)
        #expect(server.names(.shared).contains { $0.hasPrefix("word-") })
        #expect(server.names(.history).count { $0.hasPrefix("dictation-") } == 1)
        #expect(counted(again) == 1)
    }

    @Test func aDamagedWordsFileIsFilledFromICloud() async throws {
        let first = await mac("mac")
        first.remember("staging", heard: ["ستيجنج"])
        await first.iCloud?.turnOn([.shared])
        await first.iCloud?.finish()
        try Data("broken".utf8).write(to: root.appending(path: "mac/words.json"))
        let again = await mac("mac")
        await settle(again)
        #expect(again.words.words.map(\.written) == ["staging"])
    }

    @Test func aSettingThisVersionDoesNotKnowIsKeptInICloud() async throws {
        let first = await mac("mac")
        first.settings.theme = .nabra
        await first.iCloud?.turnOn([.shared])
        let value = try Plain.encode(Envelope(changed: .now + 5, body: Plain.encode(SharedValue.text("from the future"))))
        server.put(.shared, "setting-theme", value)
        await settle(first)
        #expect(first.settings.theme == .nabra)
        #expect(server.content(.shared, "setting-theme") == value)
    }

    @Test func aBuildWithoutTheRightsHasNoICloud() async {
        let model = await mac("plain", hasRights: false)
        #expect(model.iCloud == nil)
        model.remember("staging", heard: ["ستيجنج"])
        await say("one", on: model)
        #expect(!model.firstRun.isChoosingICloud)
        #expect(model.history.latest?.origin == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "plain/Sync").path))
        #expect(ICloudParts.ofThisApp() == nil)
    }

    @Test func nothingIsWrittenForICloudUntilItIsTurnedOn() async {
        let model = await mac("quiet")
        model.remember("staging", heard: ["ستيجنج"])
        await say("one", on: model)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "quiet/Sync").path))
        #expect(!server.exists(.shared) && !server.exists(.history) && keys.all().isEmpty)
    }

    @Test func theOfferComesAfterTheLookAndOnlyOnce() async {
        let model = await mac("fresh")
        #expect(model.firstRun.isChoosingLanguage && !model.firstRun.isChoosingICloud)
        model.firstRun.choose(.english, running: "en")
        #expect(model.firstRun.isChoosingLook && !model.firstRun.isChoosingICloud)
        model.firstRun.chooseLook()
        #expect(model.firstRun.isChoosingICloud)
        model.firstRun.chooseLookAgain()
        #expect(model.firstRun.isChoosingLook)
        model.firstRun.chooseLook()
        model.firstRun.answerICloud()
        #expect(!model.firstRun.isChoosingICloud && model.firstRun.step == .look)
        let again = await mac("fresh")
        #expect(!again.firstRun.isChoosingICloud)
    }

    @Test func someoneWhoFinishedSetupIsNotAsked() async {
        let model = await mac("finished") { $0.set(true, forKey: "finishedSetup") }
        #expect(!model.firstRun.isChoosingICloud)
    }

    private struct Phone {
        let settings: AppSettings
        let words: WordStore
        let history: History
        let iCloud: ICloud

        @MainActor func settle() async {
            for _ in 0..<3 {
                await history.waitUntilDone()
                iCloud.lookAgain(evenIfJustLooked: true)
                await iCloud.waitUntilDone()
            }
        }
    }

    private func phone() async -> Phone {
        let suite = "ehki.tests.phone.\(root.lastPathComponent)"
        suites.append(suite)
        let folder = root.appending(path: "phone")
        let key = SymmetricKey(size: .bits256)
        let settings = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        let words = WordStore(file: folder.appending(path: "words.json"))
        let history = History(limit: settings.historyLimit, open: { try EncryptedLibrary(folder: folder.appending(path: "Library"), key: key) })
        let parts = ICloudParts(cloud: FakeCloud(server), keys: keys, sharesKeychain: { true })
        let iCloud = ICloud(parts: parts, folder: folder, words: words, settings: settings, history: history)
        history.start()
        await iCloud.start()
        await history.waitUntilDone()
        return Phone(settings: settings, words: words, history: history, iCloud: iCloud)
    }

    @Test func aPhoneWithoutMeetingsSharesTheRestAndLeavesThemAlone() async throws {
        let mac = try await macWithMeetings("mac", [held("Plan")])
        mac.remember("staging", heard: ["ستيجنج"])
        await say("صباح الخير", on: mac)
        await mac.iCloud?.turnOn(Set(CloudZone.allCases))
        await settle(mac)
        let meetings = server.names(.meetings)
        #expect(!meetings.isEmpty)

        let phone = await phone()
        #expect(!phone.iCloud.isOn && phone.words.words.isEmpty)
        await phone.iCloud.turnOn([.shared, .history])
        await phone.settle()
        #expect(phone.words.words.map(\.written) == ["staging"])
        #expect(phone.history.found.map(\.text) == ["صباح الخير"])
        #expect(!phone.iCloud.sharesMeetings)

        phone.history.add(Dictation(
            date: .now, text: "من الموبايل", heard: "من الموبايل", appName: nil, appBundleID: nil, listener: .tinyASR, speakingTime: 1, waitingTime: 1
        ))
        await phone.settle()
        await settle(mac)
        #expect(mac.history.found.map(\.text) == ["من الموبايل", "صباح الخير"])
        #expect(server.names(.meetings) == meetings)
    }

    private func store(_ name: String) throws -> MeetingStore {
        try MeetingStore(folder: root.appending(path: name).appending(path: "Meetings"), key: SymmetricKey(data: Data(contentsOf: root.appending(path: name + ".key"))))
    }

    private func held(_ title: String, minutes: Int = 10, stage: Meeting.Stage = .ready) -> Meeting {
        var meeting = Meeting(title: title, started: Date(timeIntervalSince1970: 1_800_000_000.123), length: Double(minutes) * 60, stage: stage)
        meeting.lines = (0..<minutes * 15).map {
            .init(
                id: $0, track: $0.isMultiple(of: 2) ? .me : .others, start: Double($0) * 4, end: Double($0) * 4 + 3.7,
                text: "\($0) الكلام اللي اتقال في الاجتماع عن الـ release والمواعيد الجديدة بتاعة الأسبوع الجاي ومين هيراجع إيه قبل التسليم"
            )
        }
        meeting.marks = [.init(.pause, start: 1, end: 2)]
        meeting.progress.written = ["me": 12]
        meeting.notesAccount = "chatGPT"
        meeting.readyAt = Date(timeIntervalSince1970: 1_800_009_000)
        meeting.notes = MeetingNotes(
            summary: [.init(text: "اتفقنا", points: [1])], points: [.init(id: 1, kind: .task, line: 3, words: "a", text: "b", owner: "me")], writer: "Gemma 4", written: .now
        )
        return meeting
    }

    private func macWithMeetings(_ name: String, _ meetings: [Meeting]) async throws -> AppModel {
        _ = await mac(name, hasRights: false)
        let store = try store(name)
        for meeting in meetings {
            try store.files(of: meeting.id).prepare()
            try await store.save(meeting)
        }
        return await mac(name)
    }

    @Test func aTwoHourMeetingComesBackWholeButWithoutItsSound() async throws {
        let long = held("مراجعة", minutes: 120)
        let old = try await macWithMeetings("old", [long, held("short")])
        await old.iCloud?.turnOn([.meetings])
        await settle(old)
        let sent = try #require(server.content(.meetings, "meeting-\(long.id.uuidString)"))
        #expect(long.lines.count == 1_800 && sent.count > 500_000)
        let files = root.appending(path: "files")
        let record = try CloudKitCloud.record(CloudID(.meetings, "meeting-\(long.id.uuidString)"), sent, tag: nil, files: files)
        #expect(CloudKitCloud.item(record)?.content == sent && (record.encryptedValues["content"] as? Data)?.isEmpty == true)

        let new = await mac("new")
        #expect(new.meetings.all.isEmpty)
        await new.iCloud?.turnOn([.meetings])
        await settle(new)
        #expect(new.meetings.all.count == 2 && new.iCloud?.status.restoredMeetings == 2 && new.iCloud?.status.meetings == .upToDate)
        let back = try #require(new.meetings.meeting(long.id))
        #expect(back.lines == long.lines && back.marks == long.marks && back.notes == long.notes)
        #expect(back.title == long.title && back.started == long.started && back.length == long.length && back.stage == .ready)
        #expect(!back.isAudioKept && back.isSoundElsewhere == true && back.notesAccount == nil && back.progress == .init())
        #expect(new.meetings.sound(of: back.lines[0], in: back.id) == nil)
        #expect(try await store("new").all().meetings.first { $0.id == long.id } == back)
        #expect(old.meetings.meeting(long.id)?.isAudioKept == true)
    }

    @Test func namesNotesAndDeletionsOfMeetingsReachTheOtherMac() async throws {
        let (one, two) = (held("one"), held("two"))
        let first = try await macWithMeetings("first", [one, two])
        let second = await mac("second")
        await first.iCloud?.turnOn([.meetings])
        await second.iCloud?.turnOn([.meetings])
        second.meetings.rename(one.id, to: "renamed")
        second.meetings.acceptOwner(of: 1, in: one.id)
        for _ in 0..<200 where second.meetings.meeting(one.id)?.notes?.points[0].isOwnerAccepted != true { try await Task.sleep(for: .milliseconds(5)) }
        await settle(second, first)
        #expect(first.meetings.meeting(one.id)?.title == "renamed" && first.meetings.meeting(one.id)?.notes?.points[0].isOwnerAccepted == true)
        #expect(first.meetings.meeting(one.id)?.isAudioKept == true && first.meetings.meeting(one.id)?.notesAccount == "chatGPT")
        let before = server.content(.meetings, "meeting-\(two.id.uuidString)")
        first.meetings.deleteAudio(of: two.id)
        for _ in 0..<200 where first.meetings.meeting(two.id)?.isAudioKept == true { try await Task.sleep(for: .milliseconds(5)) }
        await settle(first, second)
        #expect(server.content(.meetings, "meeting-\(two.id.uuidString)") == before)
        second.meetings.delete(one.id)
        for _ in 0..<200 where first.meetings.all.count == 2 {
            try await Task.sleep(for: .milliseconds(5))
            await settle(second, first)
        }
        #expect(first.meetings.all.map(\.title) == ["two"] && second.meetings.all.map(\.title) == ["two"])
        #expect(try await store("first").all().meetings.map(\.title) == ["two"])
    }

    @Test func writingAMeetingAgainLeavesTheFinishedCopy() async throws {
        let meeting = held("one")
        let first = try await macWithMeetings("first", [meeting])
        let second = await mac("second")
        await first.iCloud?.turnOn([.meetings])
        await second.iCloud?.turnOn([.meetings])
        first.meetings.writeAgain(meeting.id)
        for _ in 0..<200 where first.meetings.meeting(meeting.id)?.stage != .writing { try await Task.sleep(for: .milliseconds(5)) }
        second.meetings.rename(meeting.id, to: "renamed")
        for _ in 0..<200 where second.meetings.meeting(meeting.id)?.title != "renamed" { try await Task.sleep(for: .milliseconds(5)) }
        await settle(first, second, first)
        #expect(first.meetings.meeting(meeting.id)?.stage == .writing && first.meetings.meeting(meeting.id)?.title == "one")
        let third = await mac("third")
        await third.iCloud?.turnOn([.meetings])
        await settle(third)
        #expect(third.meetings.all.map(\.title) == ["renamed"] && third.meetings.all.first?.lines == meeting.lines)
    }

    @Test func unfinishedMeetingsStayHereAndALostFolderComesBack() async throws {
        let (ready, writing, stuck) = (held("ready"), held("writing", stage: .writing), held("stuck", stage: .stuck))
        let model = try await macWithMeetings("one", [ready, writing, stuck])
        await model.iCloud?.turnOn([.meetings])
        await settle(model)
        #expect(server.names(.meetings) == ["meeting-\(ready.id.uuidString)"])
        await model.iCloud?.finish()
        try FileManager.default.removeItem(at: root.appending(path: "one").appending(path: "Meetings"))
        let again = await mac("one")
        await settle(again)
        #expect(again.meetings.all.map(\.title) == ["ready"] && server.names(.meetings).count == 1)
    }

    @Test func aMeetingFolderThatCannotBeOpenedDeletesNothing() async throws {
        let model = try await macWithMeetings("one", [held("ready")])
        await model.iCloud?.turnOn([.meetings])
        await settle(model)
        await model.iCloud?.finish()
        try SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.write(to: root.appending(path: "one.key"))
        try FileManager.default.removeItem(at: root.appending(path: "one").appending(path: "Library"))
        let locked = await mac("one")
        await settle(locked)
        #expect(locked.meetings.problem == .lostKey && server.names(.meetings).count == 1)
        locked.meetings.startOver()
        for _ in 0..<400 where locked.meetings.all.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
            await settle(locked)
        }
        #expect(locked.meetings.all.map(\.title) == ["ready"])
    }
}

private actor NoMicrophone: Recording {
    func start() {}
    func stop() -> [Float] { [] }
}
