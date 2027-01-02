import AVFAudio
import EhkiEngines
@testable import EhkiMeetings
import Foundation
import Testing

private let settings = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: settings["EHKI_ECHO_STEP"] != nil))
struct EchoOnThisMac {
    private struct Scene: Decodable { var drift: Double }

    private func place(_ name: String) throws -> URL { URL(filePath: try #require(settings[name])) }

    private func scenes() throws -> [URL] {
        let wanted = settings["EHKI_ECHO_SCENES"]?.split(separator: ",").map(String.init)
        return try FileManager.default.contentsOfDirectory(at: place("EHKI_ECHO_FOLDER").appending(path: "scenes"), includingPropertiesForKeys: nil)
            .filter { $0.hasDirectoryPath && wanted?.contains($0.lastPathComponent) ?? true }.sorted { $0.path < $1.path }
    }

    private func read(_ url: URL) throws -> (samples: [Float], rate: Double) {
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        return (Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))), file.processingFormat.sampleRate)
    }

    private func save(_ samples: [Float], to url: URL) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: Sound.rate, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        buffer.floatChannelData![0].update(from: samples, count: samples.count)
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
    }

    private func record(_ tracks: [(Track, [Float], rate: Double, drift: Double)], in files: MeetingFiles) throws {
        let clock = TestClock(0)
        let recorder = try MeetingRecorder(files: files, now: { clock.now })
        let length = tracks.map { Double($0.1.count) / $0.rate }.max()!
        for step in 0..<Int(length * 50) {
            for (track, samples, rate, drift) in tracks {
                let size = Int(rate / 50)
                let part = samples.dropFirst(step * size).prefix(size)
                let time = Double(step * size) / (rate * (1 + drift / 1e6))
                if !part.isEmpty { recorder.append(Chunk(samples: Array(part), rate: rate, time: time), to: track) }
            }
            clock.move(to: Double(step + 1) / 50)
            if step.isMultiple(of: 500) { recorder.settle() }
        }
        _ = recorder.finish("person")
    }

    @Test(.enabled(if: settings["EHKI_ECHO_STEP"] == "record")) func records() throws {
        for scene in try scenes() {
            let drift = try JSONDecoder().decode(Scene.self, from: Data(contentsOf: scene.appending(path: "scene.json"))).drift
            let others = try read(scene.appending(path: "others.wav"))
            for name in ["me", "own"] {
                let folder = TestFolder()
                let files = folder.files()
                let mine = try read(scene.appending(path: "\(name).wav"))
                try record([(.me, mine.samples, mine.rate, drift), (.others, others.samples, others.rate, 0)], in: files)
                let (me, theirs) = (files.read(.me), files.read(.others))
                try save(me.samples(in: 0..<me.sampleCount), to: scene.appending(path: name == "me" ? "raw.wav" : "alone.wav"))
                if name == "me" { try save(theirs.samples(in: 0..<theirs.sampleCount), to: scene.appending(path: "theirs.wav")) }
            }
        }
    }

    @Test(.enabled(if: settings["EHKI_ECHO_STEP"] == "clean")) func cleans() async throws {
        for scene in try scenes() {
            let me = try SampleSource(read(scene.appending(path: "raw.wav")).samples)
            let others = try SampleSource(read(scene.appending(path: "theirs.wav")).samples)
            var clean: [Float] = []
            let hasEcho = try await EchoRemover().clean(me, from: others) { clean += $0 }
            try save(hasEcho ? clean : me.samples(in: 0..<me.sampleCount), to: scene.appending(path: "ehki.wav"))
        }
    }

    @Test(.enabled(if: settings["EHKI_ECHO_STEP"] == "hour")) func cleansAnHour() async throws {
        let folder = TestFolder()
        let files = folder.files()
        try files.prepare()
        for (track, name) in [(Track.me, "raw"), (.others, "theirs")] {
            let writer = try SoundWriter(url: files.sound(track), records: files.records(track.rawValue))
            let parts = try scenes().map { try read($0.appending(path: "\(name).wav")).samples }
            while writer.frames < Int((Double(settings["EHKI_ECHO_SECONDS"] ?? "") ?? 3_600) * Sound.rate) { for part in parts { try writer.write(part) } }
            try writer.close()
        }
        func peak() -> Int {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return usage.ru_maxrss / 1_000_000
        }
        let before = peak()
        let began = ContinuousClock.now
        let clean = try await files.withoutEcho {}
        print("cleaned \(try clean.sampleCount / 16_000) s in \(began.duration(to: .now)), peak memory \(before) MB before, \(peak()) MB after")
    }

    @Test(.enabled(if: settings["EHKI_ECHO_STEP"] == "write")) func writes() async throws {
        let helper = ListenerHelper(
            executable: Bundle(for: TestCall.self).bundleURL.deletingLastPathComponent().appending(path: "EhkiListener"),
            voiceModel: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Vendor/transcribe/silero-vad-v6.2-F32.gguf").standardizedFileURL,
            speechModel: try place("EHKI_COHERE")
        )
        let writer = MeetingWriter(listener: CohereListener(helper: helper))
        for scene in try scenes() {
            for name in try #require(settings["EHKI_ECHO_NAME"]).split(separator: ",").map(String.init) {
                let folder = TestFolder()
                let files = folder.files()
                var meeting = Meeting(title: "Made", started: .now)
                let isWhole = name == "meeting"
                var tracks = try [(Track.me, read(scene.appending(path: isWhole ? "raw.wav" : "\(name).wav")).samples, rate: Sound.rate, drift: 0.0)]
                if isWhole {
                    try tracks.append((.others, read(scene.appending(path: "theirs.wav")).samples, Sound.rate, 0))
                } else {
                    meeting.usedHeadphones = true
                    meeting.progress.finished = [Track.others.rawValue]
                }
                try record(tracks, in: files)
                let done = try await writer.write(meeting, from: files, clean: { $0 }, waitForTurn: {}) { _, _ in }
                try JSONEncoder().encode(done.lines).write(to: scene.appending(path: "\(name).json"))
            }
        }
        await helper.stop()
    }

    @Test(.enabled(if: settings["EHKI_ECHO_STEP"] == "guard")) func guards() throws {
        for scene in try scenes() {
            func lines(_ name: some StringProtocol) throws -> [Meeting.Line] {
                try JSONDecoder().decode([Meeting.Line].self, from: Data(contentsOf: scene.appending(path: "\(name).json")))
            }
            var theirs = try lines("theirs")
            for index in theirs.indices { theirs[index].track = .others }
            let me = try SampleSource(read(scene.appending(path: "raw.wav")).samples)
            let others = try SampleSource(read(scene.appending(path: "theirs.wav")).samples)
            for name in try #require(settings["EHKI_ECHO_NAME"]).split(separator: ",") {
                let all = try lines(name) + theirs
                let kept = try RepeatedLines().remove(from: all, me: me, others: others).filter { $0.track == .me }
                for line in all where line.track == .me && !kept.contains(line) { print("dropped", scene.lastPathComponent, name, line.start, line.text) }
                try JSONEncoder().encode(kept).write(to: scene.appending(path: "\(name)-guarded.json"))
            }
        }
    }
}
