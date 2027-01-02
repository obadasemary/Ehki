import AVFAudio
import CryptoKit
import EhkiCore
import EhkiEngines
@testable import EhkiMeetings
import EhkiTranslation
import Foundation
import Testing

private let settings = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: settings["EHKI_MEETING_STEP"] != nil))
struct HourOnThisMac {
    private static let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private static let key = SymmetricKey(data: SHA256.hash(data: Data("made audio".utf8)))

    private func place(_ name: String) throws -> URL { URL(filePath: try #require(settings[name])) }
    private func store() throws -> MeetingStore { try MeetingStore(folder: place("EHKI_MEETING_FOLDER"), key: Self.key) }

    private func say(_ text: String) throws {
        let file = try place("EHKI_MEETING_LOG")
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((text + "\n").utf8))
    }

    @Test(.enabled(if: settings["EHKI_MEETING_STEP"] == "record")) func records() async throws {
        let store = try store()
        try await store.save(Meeting(id: Self.id, title: "Made call", started: .now))
        let clock = TestClock(0)
        let recorder = try MeetingRecorder(files: store.files(of: Self.id), now: { clock.now })
        var files: [(Track, AVAudioFile)] = []
        for track in Track.allCases { files.append((track, try AVAudioFile(forReading: place("EHKI_MEETING_AUDIO").appending(path: "\(track.rawValue).wav")))) }
        let speed = Double(settings["EHKI_MEETING_SPEED"] ?? "60")!
        let length = files.map { Double($0.1.length) / $0.1.processingFormat.sampleRate }.max()!
        for step in 0..<Int(length * 10) {
            let at = Double(step) / 10
            for (track, file) in files {
                let rate = file.processingFormat.sampleRate
                let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(rate / 10))!
                guard file.framePosition < file.length else { continue }
                try file.read(into: buffer)
                let samples = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
                recorder.append(Chunk(samples: samples, rate: rate, time: at), to: track)
            }
            clock.move(to: at + 0.1)
            if step.isMultiple(of: 5) { recorder.tick(isOtherAppPlaying: true) }
            if step.isMultiple(of: 10) {
                recorder.settle()
                try say("recorded \(Int(at))")
                try await Task.sleep(for: .seconds(1 / speed))
            }
        }
        try say("finished \(recorder.finish("person"))")
    }

    @Test(.enabled(if: settings["EHKI_MEETING_STEP"] == "write")) func writes() async throws {
        let store = try store()
        var meeting = try #require(try await store.all().meetings.first)
        let files = store.files(of: meeting.id)
        try say("found \(files.length()) seconds, \(meeting.lines.count) lines, \(meeting.progress.written)")
        let helper = ListenerHelper(
            executable: Bundle(for: TestCall.self).bundleURL.deletingLastPathComponent().appending(path: "EhkiListener"),
            voiceModel: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Vendor/transcribe/silero-vad-v6.2-F32.gguf").standardizedFileURL,
            speechModel: try place("EHKI_COHERE")
        )
        let began = ContinuousClock.now
        meeting = try await MeetingWriter(listener: CohereListener(helper: helper)).write(meeting, from: files, clean: { $0 }, waitForTurn: {}) { meeting, part in
            try await store.save(meeting)
            try self.say("wrote \(meeting.lines.count) lines, \(Int(part * 100))%")
        }
        await helper.stop()
        meeting.stage = .ready
        try await store.save(meeting)
        try say("ready in \(began.duration(to: .now)), \(meeting.lines.count) lines, \(meeting.lines.count(where: \.isUnsure)) unsure")
        for mark in meeting.marks { try say("mark \(mark.kind.rawValue) \(mark.track?.rawValue ?? "") \(Int(mark.start))-\(Int(mark.end))") }
        try JSONEncoder().encode(meeting).write(to: place("EHKI_MEETING_LOG").appendingPathExtension("json"))
    }

    @Test(.enabled(if: settings["EHKI_MEETING_STEP"] == "said")) func keepsWrittenLines() async throws {
        var meeting = Meeting(id: Self.id, title: "Made talk", started: .now, stage: .ready)
        let rows = try String(contentsOf: place("EHKI_MEETING_SAID"), encoding: .utf8).split(separator: "\n").map { $0.split(separator: "|", maxSplits: 1) }
        meeting.lines = rows.enumerated().map { index, row in
            Meeting.Line(id: index + 1, track: row[0] == "me" ? .me : .others, start: Double(index * 6), end: Double(index * 6 + 5), text: String(row[1]))
        }
        meeting.length = Double(rows.count * 6)
        try await store().save(meeting)
    }

    @Test(.enabled(if: settings["EHKI_MEETING_STEP"] == "notes")) func writesNotes() async throws {
        let store = try store()
        var meeting = try #require(try await store.all().meetings.first)
        let gemma = Gemma(
            store: ModelStore(folder: try place("EHKI_GEMMA")),
            executable: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Vendor/llama/llama-server").standardizedFileURL
        )
        let began = ContinuousClock.now
        let model = gemma.models()[0]
        let writer = NotesWriter(longestQuestion: gemma.longestQuestion, language: settings["EHKI_MEETING_LANGUAGE"] ?? "English") { question in
            let asked = ContinuousClock.now
            do {
                let answer = try await gemma.answer(question, with: model)
                try self.say("asked \(question.text.count), answered \(answer.count) in \(asked.duration(to: .now))\n\(answer)")
                return answer
            } catch {
                try self.say("asked \(question.text.count), failed \(error) in \(asked.duration(to: .now))")
                throw error
            }
        }
        meeting.notes = try await writer.write(meeting, by: "Gemma 4")
        await gemma.stop()
        try await store.save(meeting)
        let notes = try #require(meeting.notes)
        try say("notes in \(began.duration(to: .now)), \(notes.points.count) points, \(notes.dropped) dropped, unread \(notes.unread)")
        for sentence in notes.summary { try say("summary \(sentence.points) \(sentence.text)") }
        for point in notes.points {
            try say("\(point.kind.rawValue) [\(point.line)] \(point.text) | \(point.words) | owner \(point.owner ?? "-") date \(point.date ?? "-") agreed \(point.agreed.map(String.init) ?? "-")")
        }
    }
}
