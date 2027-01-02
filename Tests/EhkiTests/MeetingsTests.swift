@testable import Ehki
import CryptoKit
import EhkiCore
import EhkiEngines
@testable import EhkiMeetings
import EhkiTranslation
import Foundation
import Testing

private final class MadeCall: CaptureSource, @unchecked Sendable {
    private final class Open: Capturing, @unchecked Sendable {
        let call: MadeCall
        init(_ call: MadeCall) { self.call = call }
        func opening() -> Opening { call.lock.withLock { call.answer } }
        func stop() async { call.lock.withLock { (call.sink, call.stops) = (nil, call.stops + 1) } }
    }

    private let lock = NSLock()
    private var time = 100.0
    private var sink: Sink?
    private var answer = Opening.open(isAllowed: true)
    private var stops = 0
    private var testSound: Float = 0.2

    init(answer: Opening = .open(isAllowed: true), testSound: Float = 0.2) {
        self.answer = answer
        self.testSound = testSound
    }

    var isOpen: Bool { lock.withLock { sink != nil } }
    var timesStopped: Int { lock.withLock { stops } }
    func now() -> Double { lock.withLock { time } }
    private var hasHeadphones = true
    func usesHeadphones() -> Bool? { lock.withLock { hasHeadphones } }
    func unplug() { lock.withLock { hasHeadphones = false } }
    func playTestSound() async { play(0.5, me: 0.001, others: testSound) }

    func open(microphone _: String?, _ sink: Sink) -> any Capturing {
        lock.withLock { self.sink = sink }
        return Open(self)
    }

    func play(_ seconds: Double, me: Float = 0.2, others: Float = 0.2) {
        for _ in 0..<Int(seconds * 10) {
            let (sink, at) = lock.withLock { (self.sink, time) }
            for (track, level) in [(Track.me, me), (.others, others)] {
                let samples = (0..<1600).map { Float(sin(Double($0) * 0.2)) * level }
                sink?.sound(track, Chunk(samples: samples, rate: 16_000, time: at))
            }
            lock.withLock { time = at + 0.1 }
            sink?.tick(true)
        }
    }
}

private actor MadeWords: MeetingListener {
    private var failures: Int
    private(set) var checks = 0
    init(failures: Int = 0) { self.failures = failures }

    func voice(in sound: MeetingSound) throws -> [Float] {
        checks += 1
        if failures > 0 {
            failures -= 1
            throw EngineError.serverStopped
        }
        return try (0..<sound.sampleCount / SpeechCutter.frame).map { $0 % 200 < 100 ? 0.95 : 0.01 }
    }

    func hear(_ range: Range<Int>, of _: MeetingSound) -> HeardPiece? {
        HeardPiece(start: Double(range.lowerBound) / 16_000, end: Double(range.upperBound) / 16_000, text: "ننزلها يوم الأربع")
    }
}

private actor NoMicrophone: Recording {
    func start() {}
    func stop() -> [Float] { [] }
}

@MainActor
final class MeetingsTests {
    private static let answer = #"{"points":[{"kind":"task","line":1,"words":"ننزلها يوم الأربع","owner":"me","date":"يوم الأربع","text":"تنزل يوم الأربع"}]}"#
    private static var models: [AppModel] = []
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let folder = URL.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString)")
    private let key = SymmetricKey(size: .bits256)
    private var date = Date(timeIntervalSince1970: 1_800_000_000)

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
        try? FileManager.default.removeItem(at: folder)
    }

    private func make(
        _ call: MadeCall = MadeCall(), words: any MeetingListener = MadeWords(), ready: Bool = true, canListen: Bool = true, key: SymmetricKey? = nil,
        gemma: DemoTranslation? = nil, chatGPT: DemoTranslation? = nil
    ) async -> AppModel {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(ready, forKey: "meetingsAreReady")
        var place = Place(
            folder: folder, defaults: defaults, listensToKeys: false, openLibrary: { MemoryLibrary() }, setLibraryAside: {}, canListen: { canListen },
            canType: { false }, microphones: { [] }, defaultMicrophone: { nil }, makeRecorder: { _, _ in NoMicrophone() },
            makeMeter: { _, _ in NoMicrophone() }
        )
        let (meetings, used) = (place.meetingsFolder, key ?? self.key)
        place.openMeetings = { try MeetingStore(folder: meetings, key: used) }
        place.meetingSound = call
        place.meetingListener = words
        place.translationWays = [.chatGPT: .browser(chatGPT ?? DemoTranslation()), .gemma: .download(gemma ?? DemoTranslation(answer: Self.answer))]
        let model = AppModel(place: place)
        Self.models.append(model)
        await model.meetings.open()
        return model
    }

    private func until(_ what: String, _ isTrue: () -> Bool) async throws {
        for _ in 0..<500 {
            if isTrue() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("waited for: \(what)")
        throw CancellationError()
    }

    private func connect(_ id: TranslatorID, in model: AppModel) async throws {
        let account = try #require(model.translation.account(id))
        account.connect()
        await account.waitUntilDone()
    }

    @Test func aMeetingGoesFromStartToTranscript() async throws {
        let call = MadeCall()
        let model = await make(call)
        #expect(!model.meetings.isRecording)
        model.meetings.record(title: "  مراجعة ")
        #expect(model.meetings.isRecording)
        call.play(12)
        try await until("the time moves") { model.meetings.live.seconds > 11 }
        #expect(model.meetings.live.me > -40)
        await model.meetings.stop()
        #expect(!model.meetings.isRecording && !call.isOpen)
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
        let meeting = try #require(model.meetings.all.first)
        #expect(meeting.title == "مراجعة")
        #expect(abs(meeting.length - 12) < 0.2)
        #expect(Set(meeting.lines.map(\.track)) == [.me, .others])
        #expect(meeting.notes == nil)
        #expect(model.meetings.sound(of: meeting.lines[0], in: meeting.id) != nil)
    }

    @Test func nothingStartsByItselfOrBeforeTheTest() async throws {
        let call = MadeCall()
        let model = await make(call, ready: false)
        #expect(!call.isOpen)
        model.meetings.record()
        #expect(!model.meetings.isRecording && !call.isOpen)
        model.meetings.tryRecording()
        try await until("the test") { model.meetings.setup == .ready }
        #expect(model.meetings.setupProblem == nil)
        try await until("the test closes") { !call.isOpen }
        #expect(!model.meetings.isRecording)
    }

    @Test(arguments: [(true, Meetings.SetupProblem.othersNotHeard), (false, .othersNotAllowed)])
    func theTestSaysWhyTheOthersAreNotHeard(isAllowed: Bool, problem: Meetings.SetupProblem) async throws {
        let model = await make(MadeCall(answer: .open(isAllowed: isAllowed), testSound: 0), ready: false)
        model.meetings.tryRecording()
        try await until("a reason") { model.meetings.setupProblem != nil }
        #expect(model.meetings.setupProblem == problem)
        #expect(model.meetings.setup == .needed)
    }

    @Test func aStartWithoutTheMicrophoneIsSaidAndLeavesNoMeeting() async {
        let call = MadeCall()
        let model = await make(call, canListen: false)
        model.meetings.record()
        #expect(model.meetings.problem == .cannotStart)
        #expect(!model.meetings.isRecording && !call.isOpen && model.meetings.all.isEmpty)
    }

    @Test func aStartThatCannotWriteIsSaidAndCanBeTriedAgain() async throws {
        let call = MadeCall()
        let model = await make(call)
        let meetings = model.place.meetingsFolder
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: meetings.path)
        model.meetings.record()
        #expect(model.meetings.problem == .cannotStart)
        #expect(!model.meetings.isRecording && !call.isOpen && model.meetings.all.isEmpty)
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: meetings.path)
        model.meetings.record()
        #expect(model.meetings.isRecording && model.meetings.problem == nil)
        await model.meetings.stop()
    }

    @Test func pausingClosesTheMicrophoneAndResumingOpensIt() async throws {
        let call = MadeCall()
        let model = await make(call)
        model.meetings.record()
        call.play(2)
        model.meetings.pause()
        try await until("closed") { !call.isOpen }
        call.play(5)
        model.meetings.resume()
        try await until("open") { call.isOpen }
        call.play(2)
        await model.meetings.stop()
        let meeting = try #require(model.meetings.all.first)
        #expect(abs(meeting.length - 4) < 0.3)
    }

    @Test func unpluggingHeadphonesDuringAMeetingIsRemembered() async throws {
        let call = MadeCall()
        let model = await make(call)
        model.meetings.record()
        #expect(model.meetings.current?.usedHeadphones == true)
        call.unplug()
        try await until("it is noticed") { model.meetings.current?.usedHeadphones == false && model.meetings.all.first?.usedHeadphones == false }
        await model.meetings.stop()
        #expect(model.meetings.all.first?.usedHeadphones == false)
    }

    @Test func aRefusedOtherSideIsSaid() async throws {
        let model = await make(MadeCall(answer: .open(isAllowed: false)))
        model.meetings.record()
        try await until("the warning") { model.meetings.isOtherSideRefused }
        await model.meetings.stop()
    }

    @Test func quittingStopsTheMeetingAndTheNextOpeningWritesIt() async throws {
        let call = MadeCall()
        let model = await make(call)
        model.meetings.record()
        call.play(6)
        await model.finishBeforeQuitting()
        #expect(model.meetings.all.first?.stage == .writing)
        let again = await make()
        try await until("the transcript") { again.meetings.all.first?.stage == .ready }
        #expect(again.meetings.all[0].wasInterrupted == false)
    }

    @Test func aCrashedMeetingIsFoundAndWritten() async throws {
        let store = try MeetingStore(folder: folder.appending(path: "Meetings", directoryHint: .isDirectory), key: key)
        let meeting = Meeting(title: "Crashed", started: date)
        try await store.save(meeting)
        let call = MadeCall()
        let recorder = try MeetingRecorder(files: store.files(of: meeting.id), now: { call.now() })
        let capture = call.open(microphone: nil, Sink(sound: { recorder.append($1, to: $0) }, tick: { recorder.tick(isOtherAppPlaying: $0) }))
        call.play(10)
        recorder.settle()
        let model = await make()
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
        #expect(model.meetings.all[0].wasInterrupted)
        #expect(model.meetings.all[0].length > 8)
        #expect(!model.meetings.all[0].lines.isEmpty)
        await capture.stop()
    }

    @Test func aTranscriptThatKeepsFailingStopsAndCanBeTriedAgain() async throws {
        let call = MadeCall()
        let model = await make(call, words: MadeWords(failures: 3))
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        for _ in 0..<2 {
            if model.meetings.all.first?.stage == .stuck { break }
            try? await until("stuck") { model.meetings.all.first?.stage == .stuck }
        }
        #expect(model.meetings.all.first?.stage == .stuck)
        #expect(model.meetings.all.first?.isAudioKept == true)
        model.meetings.writeAgain(model.meetings.all[0].id)
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
    }

    @Test func textGoesNowhereUntilAnAccountForNotesIsChosen() async throws {
        let (gemma, chatGPT) = (DemoTranslation(answer: Self.answer), DemoTranslation(answer: Self.answer))
        let call = MadeCall()
        let model = await make(call, gemma: gemma, chatGPT: chatGPT)
        try await connect(.chatGPT, in: model)
        try await connect(.gemma, in: model)
        #expect(model.meetings.notesAccount == nil)
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
        let id = model.meetings.all[0].id
        model.meetings.writeNotes(of: id)
        #expect(model.meetings.writingNotes.isEmpty)
        #expect(await gemma.questions.isEmpty)
        model.meetings.notesWriter = .gemma
        model.meetings.writeNotes(of: id)
        try await until("the notes") { model.meetings.all.first?.notes != nil }
        #expect(await chatGPT.questions.isEmpty)
        let point = try #require(model.meetings.all[0].notes?.points.first)
        #expect(point.owner == "me" && !point.isOwnerAccepted)
        model.meetings.acceptOwner(of: point.id, in: id)
        try await until("accepted") { model.meetings.all[0].notes?.points.first?.isOwnerAccepted == true }
    }

    @Test func notesAreAutomaticOnlyForTheAccountChosenAtTheStart() async throws {
        let (gemma, chatGPT) = (DemoTranslation(answer: Self.answer), DemoTranslation(answer: Self.answer))
        let call = MadeCall()
        let model = await make(call, gemma: gemma, chatGPT: chatGPT)
        try await connect(.chatGPT, in: model)
        try await connect(.gemma, in: model)
        model.meetings.notesWriter = .gemma
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        try await until("the notes") { model.meetings.all.first?.notes?.writer == TranslatorID.gemma.name }
        model.meetings.record()
        model.meetings.notesWriter = .chatGPT
        call.play(4)
        await model.meetings.stop()
        try await until("the transcript") { model.meetings.all.count == 2 && model.meetings.all.allSatisfy { $0.stage == .ready } }
        #expect(await chatGPT.questions.isEmpty)
    }

    @Test func failedNotesLeaveTheTranscriptWhole() async throws {
        let call = MadeCall()
        let broken = DemoTranslation(answer: Self.answer)
        let model = await make(call, gemma: broken)
        try await connect(.gemma, in: model)
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
        model.meetings.notesWriter = .gemma
        await broken.fail(with: TranslationProblem.overLimit)
        model.meetings.writeNotes(of: model.meetings.all[0].id)
        try await until("the problem") { model.meetings.notesProblems.values.first == .overLimit }
        #expect(model.meetings.all[0].notes == nil && !model.meetings.all[0].lines.isEmpty)
    }

    @Test func audioGoesSevenDaysAfterTheTranscriptAndTheTextStays() async throws {
        let call = MadeCall()
        let model = await make(call)
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        try await until("the transcript") { model.meetings.all.first?.stage == .ready }
        let id = model.meetings.all[0].id
        let audio = folder.appending(path: "Meetings/\(id.uuidString)/audio")
        let later = Meetings(model: model, now: { .now + 6.9 * 86_400 })
        await later.open()
        #expect(later.all[0].isAudioKept && FileManager.default.fileExists(atPath: audio.path))
        let muchLater = Meetings(model: model, now: { .now + 7.1 * 86_400 })
        await muchLater.open()
        try await until("deleted") { muchLater.all.first?.isAudioKept == false }
        #expect(!FileManager.default.fileExists(atPath: audio.path))
        #expect(!muchLater.all[0].lines.isEmpty)
        #expect(muchLater.sound(of: muchLater.all[0].lines[0], in: id) == nil)
    }

    @Test func aDeletedMeetingLeavesNothing() async throws {
        let call = MadeCall()
        let model = await make(call)
        model.meetings.record()
        call.play(4)
        await model.meetings.stop()
        let id = model.meetings.all[0].id
        model.meetings.delete(id)
        #expect(model.meetings.all.isEmpty)
        let path = folder.appending(path: "Meetings/\(id.uuidString)").path
        try await until("gone") { !FileManager.default.fileExists(atPath: path) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!FileManager.default.fileExists(atPath: path) && model.meetings.all.isEmpty)
    }

    @Test func aWrongKeyIsSaidAndOldMeetingsArePutAside() async throws {
        _ = await make()
        let model = await make(key: SymmetricKey(size: .bits256))
        #expect(model.meetings.problem == .lostKey)
        #expect(!model.meetings.canRecord)
        model.meetings.startOver()
        try await until("a new list") { model.meetings.canRecord }
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("Meetings-set-aside") }
        #expect(kept.count == 1)
    }

    @Test func aPlaceThatIsNotRealHasNoRealSound() async {
        var place = Place(folder: folder, defaults: UserDefaults(suiteName: suite)!, listensToKeys: false)
        #expect(place.callSound is NoMeetingSound)
        place.meetingSound = MadeCall()
        #expect(place.callSound is MadeCall)
    }

    @Test func markdownHoldsNotesTranscriptDoubtsAndGaps() {
        let text = MeetingText.markdown(Demo.meeting())
        #expect(text.hasPrefix("# مراجعة الأسبوع"))
        #expect(text.contains("- [ ] تجربة شاشة الدفع. — Suggested: The others · before Wednesday (0:41)"))
        #expect(text.contains("- [ ] إرسال الـ screenshots لسارة. — You"))
        #expect(text.contains("**You** (0:52): ماشي _(Not sure)_"))
        #expect(text.contains("_0:31 · Sound here was not written · 0:05_"))
    }

    @Test func theReadyMessageNamesTheAccountOnlyWhenTextLeavesTheMac() {
        #expect(!MeetingText.message(days: 7, online: nil).contains("processed"))
        #expect(MeetingText.message(days: 7, online: "ChatGPT").contains("processed by ChatGPT"))
    }

    @Test func aLineBecomesSoundThatPlays() {
        let data = MeetingPlayer.wave([0, 0.5, -1])
        #expect(data.count == 50)
        #expect(data.prefix(4) == Data("RIFF".utf8))
    }

    @Test func clockShowsHoursOnlyWhenNeeded() {
        #expect([65.9, 3_725, 0, -3].map(\.clock) == ["1:05", "1:02:05", "0:00", "0:00"])
    }
}
