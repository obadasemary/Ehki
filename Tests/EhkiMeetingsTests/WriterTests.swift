import EhkiEngines
@testable import EhkiMeetings
import Foundation
import Testing

private actor MadeListener: MeetingListener {
    private(set) var heard: [(track: String, range: Range<Int>)] = []
    private let voiced: [Range<Double>]
    private let chance: Float
    private let text: @Sendable (Int) -> String?

    init(voiced: [Range<Double>], chance: Float = 0.95, text: @escaping @Sendable (Int) -> String? = { "سطر رقم \($0)" }) {
        self.voiced = voiced
        self.chance = chance
        self.text = text
    }

    func voice(in sound: MeetingSound) throws -> [Float] {
        let count = try sound.sampleCount / SpeechCutter.frame
        return (0..<count).map { index in
            let time = Double(index * SpeechCutter.frame) / Sound.rate
            return voiced.contains { $0.contains(time) } ? chance : 0.01
        }
    }

    func hear(_ range: Range<Int>, of sound: MeetingSound) -> HeardPiece? {
        heard.append((sound.url.deletingPathExtension().lastPathComponent, range))
        return text(heard.count).map {
            HeardPiece(start: Double(range.lowerBound) / Sound.rate, end: Double(range.upperBound) / Sound.rate, text: $0)
        }
    }
}

struct WriterTests {
    private func call(_ folder: TestFolder, seconds: Double = 40) throws -> (Meeting, MeetingFiles) {
        let meeting = Meeting(title: "Made", started: .now)
        let call = try TestCall(folder.files(meeting.id))
        call.run(seconds)
        _ = call.recorder.finish("person")
        return (meeting, call.files)
    }

    @Test func bothTracksAreWrittenInOrderAndNoPieceIsTooLong() async throws {
        let folder = TestFolder()
        let (meeting, files) = try call(folder)
        let listener = MadeListener(voiced: [1..<20, 25..<30])
        let done = try await MeetingWriter(listener: listener).write(meeting, from: files, clean: { $0 + "!" }, waitForTurn: {}) { _, _ in }
        #expect(Set(done.lines.map(\.track)) == [.me, .others])
        #expect(done.lines.map(\.start) == done.lines.map(\.start).sorted())
        #expect(done.lines.map(\.id) == Array(1...done.lines.count))
        #expect(done.lines.allSatisfy { $0.end - $0.start <= 12.01 && $0.text.hasSuffix("!") && !$0.isUnsure })
        #expect(done.progress.finished == ["me", "others"])
        #expect(!done.marks.contains { $0.kind == .notWritten && $0.start > 1 && $0.end < 19 })
    }

    @Test func aStoppedTranscriptContinuesWithoutRepeatingLines() async throws {
        let folder = TestFolder()
        let (meeting, files) = try call(folder)
        let voiced = [1.0..<5, 7..<11, 13..<17, 19..<23, 25..<29]
        let whole = try await MeetingWriter(listener: MadeListener(voiced: voiced, text: { _ in "كلام" }))
            .write(meeting, from: files, clean: { $0 }, waitForTurn: {}) { _, _ in }
        var half = whole
        let cut = whole.lines.filter { $0.track == .me }[1].end
        half.lines = whole.lines.filter { $0.track == .me && $0.end <= cut }
        half.marks = []
        half.progress.finished = []
        half.progress.written = ["me": cut]
        let listener = MadeListener(voiced: voiced, text: { _ in "كلام" })
        let done = try await MeetingWriter(listener: listener).write(half, from: files, clean: { $0 }, waitForTurn: {}) { _, _ in }
        #expect(done.lines == whole.lines)
        let again = await listener.heard.filter { $0.track == "me" && Double($0.range.upperBound) / Sound.rate <= cut }
        #expect(again.isEmpty)
    }

    @Test func wordsThatMayNotBeSpeechAreKeptAndMarked() async throws {
        let folder = TestFolder()
        let (meeting, files) = try call(folder, seconds: 20)
        let done = try await MeetingWriter(listener: MadeListener(voiced: [3..<5], chance: 0.55)).write(
            meeting, from: files, clean: { $0 }, waitForTurn: {}
        ) { _, _ in }
        #expect(!done.lines.isEmpty)
        #expect(done.lines.allSatisfy { $0.isUnsure })
    }

    @Test func aPieceWithNoWordsLeavesAMark() async throws {
        let folder = TestFolder()
        let (meeting, files) = try call(folder, seconds: 20)
        let done = try await MeetingWriter(listener: MadeListener(voiced: [3..<8], text: { _ in "" })).write(
            meeting, from: files, clean: { $0 }, waitForTurn: {}
        ) { _, _ in }
        #expect(done.lines.isEmpty)
        for track in Track.allCases { #expect(done.marks.contains { $0.kind == .notWritten && $0.track == track }) }
    }

    @Test func aListenerThatStopsAnsweringIsAnErrorNotAnEmptyTranscript() async throws {
        let folder = TestFolder()
        let (meeting, files) = try call(folder)
        await #expect(throws: (any Error).self) {
            try await MeetingWriter(listener: MadeListener(voiced: [1..<4, 6..<9, 11..<14, 16..<19], text: { _ in nil })).write(
                meeting, from: files, clean: { $0 }, waitForTurn: {}
            ) { _, _ in }
        }
    }
}
