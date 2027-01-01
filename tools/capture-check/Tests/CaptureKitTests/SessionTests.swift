@testable import CaptureKit
import Foundation
import Testing

struct Scene {
    var mode = Mode.call
    var app: CallApp? = .zoom
    var seconds = 70.0
    var voice: Float = -30
    var theirs: Float = -25
    var echo: Float?
    var headphones = false
    var held = true
    var deaf = false
    var hole: ClosedRange<Double>?
    var change: ClosedRange<Double>?
    var finish = true

    func run(in store: Store) throws -> Session {
        var noise = Noise(UInt64(seconds) + 3)
        let rate = 16_000.0
        let clock = TestClock()
        let origin = clock.now
        let session = try store.create(SessionInfo(mode: mode, app: app))
        let recorder = try Recorder(session: session, now: { clock.now })
        var mine = noise.speech(seconds: seconds, rate: rate, level: -75)
        var others = noise.speech(seconds: seconds, rate: rate, level: theirs)
        for index in 0..<Int(42 * rate) where index < others.count { others[index] *= 0.0001 }
        for sentence in 0..<10 {
            let start = Int((1 + Double(sentence) * 4) * rate)
            let voice = noise.speech(seconds: 3, rate: rate, level: voice)
            for (index, value) in voice.enumerated() where start + index < mine.count { mine[start + index] += value }
        }
        if let echo {
            let scale = pow(10, (echo - theirs) / 20)
            let lag = Int(0.045 * rate)
            for index in lag..<mine.count { mine[index] += others[index - lag] * scale }
        }
        if deaf { others = [Float](repeating: 0, count: others.count) }
        var microphone = Event(.microphone, at: 0.001)
        microphone.microphone = Microphone(id: "a", kind: "bltn")
        recorder.add(microphone)
        let playing = app == .zoom ? "us.zoom.xos" : "com.google.Chrome.helper"
        let activity = Activity(holders: held ? [playing] : [], playing: [playing])
        let size = 1_600
        for low in stride(from: 0, to: mine.count, by: size) {
            let time = Double(low) / rate
            let high = min(low + size, mine.count)
            clock.move(to: origin + Double(high) / rate)
            if let change, abs(time - change.lowerBound) < 0.05 { recorder.add(Event(.interrupted, at: time, track: .me, note: "input-changed")) }
            if let change, abs(time - change.upperBound) < 0.05 { recorder.add(Event(.recovered, at: time, track: .me)) }
            let missing = hole?.contains(time) ?? false || change?.contains(time) ?? false
            if !missing { recorder.append(Chunk(samples: Array(mine[low..<high]), rate: rate, time: origin + time, channelLevels: [-30]), to: .me) }
            recorder.append(Chunk(samples: Array(others[low..<high]), rate: rate, time: origin + time), to: .others)
            recorder.tick(activity: activity, route: Route(headphones: headphones, kind: "bltn"))
            recorder.settle()
        }
        for sentence in 0..<10 {
            var event = Event(.sentence, at: 4 + Double(sentence) * 4)
            event.sentence = sentence
            event.take = 0
            event.gap = Gap(start: 1 + Double(sentence) * 4, length: 3)
            recorder.add(event)
        }
        if finish { try recorder.finish("stop") } else { recorder.settle() }
        return session
    }
}

actor Scripted: Listening {
    private var left: [String]
    init(_ answers: [String]) { left = answers }
    func hear(_: [Float]) -> String { left.isEmpty ? "" : left.removeFirst() }
}

@Suite struct SessionTests {
    private func outcome(_ scene: Scene, listener: (any Listening)? = nil) async throws -> Outcome {
        let store = Store(root: try scratch().appending(path: "Recordings"))
        defer { _ = try? store.deleteEverything() }
        return try await Analysis(scene.run(in: store)).run(listener: listener)
    }

    @Test func aCleanCall() async throws {
        let result = try await outcome(Scene())
        #expect(result.finished)
        #expect(abs(result.seconds - 70) < 0.01)
        let take = try #require(result.takes.first)
        #expect(take.sentences == 10)
        #expect(take.held)
        #expect(abs(take.speech + 28) < 4)
        #expect(result.myLongestLoss == 0)
        #expect(result.heardSeconds > 20)
        let echo = try #require(result.echoSpeakers)
        #expect(echo.windows >= 5)
        #expect(echo.share == 0)
    }

    @Test func aQuietMicrophoneShowsItsNumber() async throws {
        let normal = try await outcome(Scene()).takes[0]
        let quiet = try await outcome(Scene(voice: -55)).takes[0]
        #expect(abs((normal.speech - quiet.speech) - 25) < 1)
        #expect(abs((quiet.gain - normal.gain) - 25) < 1)
    }

    @Test func echoIsFoundWithItsLagAndLevel() async throws {
        let echo = try #require(try await outcome(Scene(echo: -45)).echoSpeakers)
        #expect(echo.share > 0.9)
        #expect(abs(echo.lag - 0.045) < 0.001)
        #expect(abs(try #require(echo.level) + 45) < 3)
    }

    @Test func aHoleIsCountedAndADeviceChangeIsSeparate() async throws {
        let hole = try await outcome(Scene(hole: 50...53))
        #expect(abs(hole.myLongestLoss - 3) < 0.25)
        let change = try await outcome(Scene(change: 50...52))
        #expect(change.myLongestLoss == 0)
        #expect(change.changes.count == 1)
        #expect(abs(try #require(change.changes[0].seconds) - 2) < 0.2)
    }

    @Test func aDeafTapIsNoticedInTime() async throws {
        let result = try await outcome(Scene(deaf: true))
        #expect(try #require(result.deafAfter) < 60)
        #expect(result.heardSeconds == 0)
    }

    @Test func anUnfinishedRecordingCanStillBeRead() async throws {
        let result = try await outcome(Scene(finish: false))
        #expect(!result.finished)
        #expect(abs(result.seconds - 70) < 0.2)
        #expect(result.takes.first?.sentences == 10)
    }

    @Test func theReportJudgesOnlyWhatItCan() async throws {
        #expect(Report(Numbers()).verdict == .open)
        let perfect = Words.sentences
        var numbers = Numbers()
        numbers.results.append(try await outcome(Scene(mode: .quiet, app: nil, held: false), listener: Scripted(perfect)))
        for app in [CallApp.zoom, .meet] {
            for headphones in [false, true] {
                numbers.results.append(try await outcome(
                    Scene(app: app, voice: -50, headphones: headphones, change: headphones ? 50...52 : nil), listener: Scripted(perfect)))
            }
        }
        var long = numbers.results[0]
        long.mode = .long
        long.takes = []
        long.seconds = 3_600
        long.playingSeconds = 3_500
        long.heardSeconds = 3_000
        numbers.results.append(long)
        numbers.preparations = [Preparation(microphone: true, heard: false, noticed: 3), Preparation(microphone: true, heard: true)]
        let good = Report(numbers)
        #expect(good.verdict == .pass, "\(good.markdown)")

        numbers.results[1] = try await outcome(Scene(), listener: Scripted(Array(perfect.prefix(6))))
        #expect(Report(numbers).rows[0].verdict == .fail)
        numbers.results[1] = try await outcome(Scene(held: false), listener: Scripted(perfect))
        #expect(Report(numbers).rows[0].verdict == .open)
        #expect(Report(numbers).rows[0].detail.contains("\(Report.words)"))
        numbers.results[1] = try await outcome(Scene(echo: -45), listener: Scripted(perfect))
        #expect(Report(numbers).verdict == .pass)
        #expect(Report(numbers).headline != Verdict.pass.rawValue)
        numbers.results[1] = try await outcome(Scene())
        #expect(Report(numbers).rows[0].verdict == .open)
        numbers.results[1] = try await outcome(Scene(hole: 50...53), listener: Scripted(perfect))
        #expect(Report(numbers).verdict == .fail)
    }
}
