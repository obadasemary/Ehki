import AppKit
import CaptureKit
import SwiftUI

final class FakeBackend: Backend, @unchecked Sendable {
    private let clock = TestClock()
    private let audible: Bool
    private var sink: Sink?
    init(audible: Bool) { self.audible = audible }

    func now() -> Double { clock.now }
    func askMicrophone() async -> Bool { true }
    func activity() -> Activity { Activity() }
    func route() -> Route? { Route(headphones: false, kind: "test") }

    func open(_ sink: Sink) -> any Capturing {
        self.sink = sink
        emit()
        return FakeCapture()
    }

    func playTestSound(_: URL) async { emit() }

    private func emit() {
        for track in Track.allCases where track == .me || audible {
            sink?.sound(track, Chunk(samples: [Float](repeating: track == .me ? 0.01 : 0.1, count: 160), rate: 16_000, time: clock.now))
        }
    }
}

struct FakeCapture: Capturing {
    func opening() -> Opening { .open(probe: true, answered: 0) }
    func stop() async {}
}

enum Synthetic {
    static func run(_ command: String, _ folder: URL, _ more: [String]) async {
        do {
            switch command {
            case "--synthetic-write": try await write(folder)
            case "--synthetic-read": try await read(folder)
            case "--synthetic-words": try await words(folder, speech: URL(filePath: more[0]))
            case "--render": try await render(folder)
            default: fail("unknown command")
            }
        } catch {
            fail("\(error)")
        }
    }

    private static func fail(_ text: String) -> Never {
        FileHandle.standardError.write(Data((text + "\n").utf8))
        exit(1)
    }

    private static func write(_ folder: URL) async throws {
        let clock = TestClock()
        let origin = clock.now
        var noise = Noise(5)
        let recorder = try Recorder(session: Store(root: folder).create(SessionInfo(mode: .long)), now: { clock.now })
        for step in 0..<36_000 {
            let time = Double(step) / 10
            clock.move(to: origin + time + 0.1)
            recorder.append(Chunk(samples: noise.speech(seconds: 0.1, rate: 48_000, level: -50), rate: 48_000, time: origin + time), to: .me)
            recorder.append(Chunk(samples: noise.speech(seconds: 0.1, rate: 44_100, level: -25), rate: 44_100, time: origin + time), to: .others)
            recorder.tick(activity: Activity(playing: ["test"]), route: Route(headphones: false, kind: "test"))
            recorder.settle()
            if step % 10 == 0 {
                print(step / 10)
                fflush(stdout)
            }
            if ProcessInfo.processInfo.environment["PACE"] != nil { try await Task.sleep(for: .milliseconds(10)) }
        }
        try recorder.finish("stop")
    }

    private static func read(_ folder: URL) async throws {
        for session in Store(root: folder).sessions() {
            let result = try await Analysis(session).run(listener: nil)
            print("seconds \(result.seconds) finished \(result.finished) loss \(result.myLoss) \(result.othersLoss) heard \(result.heardSeconds)")
            print("dead \(result.deadBlocks) echo \(result.echoSpeakers?.share ?? -1) drift \(result.myDrift ?? 0) \(result.othersDrift ?? 0)")
        }
    }

    private static func words(_ folder: URL, speech: URL) async throws {
        guard let listener = await Main.listener() else { fail("no listener") }
        var numbers = Numbers()
        let store = Store(root: folder)
        for (mode, scale) in [(Mode.quiet, Float(1)), (.call, 0.004)] {
            let clock = TestClock()
            let origin = clock.now
            var noise = Noise(4)
            let recorder = try Recorder(session: store.create(SessionInfo(mode: mode, app: mode == .call ? .zoom : nil)), now: { clock.now })
            var microphone = Event(.microphone, at: 0.001)
            microphone.microphone = Microphone(id: "test", kind: "test")
            recorder.add(microphone)
            recorder.tick(activity: Activity(holders: ["us.zoom.xos"], playing: []), route: Route(headphones: false, kind: "test"))
            var at = 0.0
            for index in Words.sentences.indices {
                let voice = try WaveReader(url: speech.appending(path: "\(index).wav")).read(from: 0, count: 16_000 * 60)
                let floor = noise.speech(seconds: Double(voice.count) / 16_000 + 0.01, rate: 16_000, level: -95)
                let length = Double(voice.count) / 16_000
                recorder.append(Chunk(samples: zip(voice, floor).map { $0 * scale + $1 }, rate: 16_000, time: origin + at, channelLevels: [-40]), to: .me)
                var event = Event(.sentence, at: at + length)
                event.sentence = index
                event.take = 0
                event.gap = Gap(start: at, length: length)
                recorder.add(event)
                at += length
                clock.move(to: origin + at)
                recorder.settle()
            }
            try recorder.finish("stop")
            numbers.results.append(try await Analysis(recorder.session).run(listener: listener))
        }
        for take in numbers.results.flatMap(\.takes) { print("speech \(take.speech) gain \(take.gain) hits \(take.hits ?? -1) of \(Report.words)") }
        print(Report(numbers).rows[0])
        print("deleted", try store.deleteEverything().files, "left", store.contents().files)
    }

    @MainActor static func demo(_ model: CheckModel) async {
        print("window", NSApp.windows.contains { $0.isVisible })
        await model.prepare()
        model.start(.quiet)
        model.beginReading()
        for _ in 0..<10 { model.nextSentence() }
        try? await Task.sleep(for: .seconds(1))
        print("recording", model.phase == .recording, "badge", NSApp.dockTile.badgeLabel ?? "-")
        await model.stop()
        print("sentences", model.numbers.results.first?.takes.first?.sentences ?? 0)
        model.deleteEverything()
        print(model.message ?? model.problem ?? "-")
        fflush(stdout)
        NSApp.terminate(nil)
    }

    @MainActor private static func render(_ folder: URL) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        let model = CheckModel(backend: FakeBackend(audible: false), home: folder.appending(path: "home"), listener: { nil })
        func snap(_ name: String, _ view: some View) throws {
            let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
            host.frame = CGRect(x: 0, y: 0, width: 860, height: name == "report" ? 1_150 : 720)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
            host.cacheDisplay(in: host.bounds, to: image)
            try image.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))
        }
        for page in Page.allCases { try snap("\(page)", CheckView(model: model, page: page)) }
        await model.prepare()
        guard !model.ready, model.problem != nil else { fail("a refused permission was not noticed") }
        try snap("refused", CheckView(model: model))
        let hearing = CheckModel(backend: FakeBackend(audible: true), home: folder.appending(path: "home"), listener: { nil })
        await hearing.prepare()
        guard hearing.ready else { fail("a working setup was not accepted") }
        hearing.start(.call, app: .zoom)
        hearing.beginReading()
        hearing.nextSentence()
        try await Task.sleep(for: .milliseconds(300))
        hearing.switchHeadphones()
        try await Task.sleep(for: .milliseconds(1_200))
        try snap("recording", CheckView(model: hearing, page: .call, agreed: true))
        for _ in 1..<10 { hearing.nextSentence() }
        await hearing.stop()
        guard hearing.numbers.results.first?.takes.first?.sentences == 10,
              hearing.numbers.results.first?.takes.first?.headphones == true, hearing.unfinished.isEmpty, hearing.stored.files == 4 else { fail("the session is incomplete") }
        hearing.deleteEverything()
        guard hearing.stored.files == 0, hearing.problem == nil else { fail("deletion failed") }
        print("refused noticed, recorded, 10 sentences, deleted:", hearing.message ?? "-")
    }
}
