import EhkiEngines
@testable import EhkiMeetings
import Foundation
import Testing

private struct Dice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state >> 40) / Float(1 << 23) - 1
    }
}

private enum MadeVoice {
    static func talk(_ parts: [Range<Double>], seconds: Double, seed: UInt64) -> [Float] {
        var dice = Dice(seed)
        var last: Float = 0
        return (0..<Int(seconds * Sound.rate)).map { index in
            let time = Double(index) / Sound.rate
            last = 0.6 * last + 0.4 * dice.next()
            guard parts.contains(where: { $0.contains(time) }) else { return 0 }
            return last * 0.3 * Float(pow(sin(.pi * 3 * time), 2))
        }
    }

    static func echo(of sound: [Float], delay: Int, level: Float, seed: UInt64) -> [Float] {
        var dice = Dice(seed)
        var path: [(Int, Float)] = [(delay, level)]
        for step in 1...30 {
            let fading: Float = exp(-Float(step) / 10)
            path.append((delay + step * 37, level * 0.4 * dice.next() * fading))
        }
        var found = [Float](repeating: 0, count: sound.count)
        for (late, share) in path { for index in late..<sound.count { found[index] += share * sound[index - late] } }
        return found
    }

    static func add(_ one: [Float], _ two: [Float]) -> [Float] { zip(one, two).map { $0 + $1 } }

    static func level(_ sound: [Float], _ range: Range<Double>) -> Float {
        Sound.decibels(Sound.rms(sound[Int(range.lowerBound * Sound.rate)..<Int(range.upperBound * Sound.rate)]))
    }
}

struct EchoRemoverTests {
    private let theirs = MadeVoice.talk([1..<8, 14..<22], seconds: 24, seed: 1)
    private let mine = MadeVoice.talk([9..<13, 17..<20], seconds: 24, seed: 2)

    private func clean(_ me: [Float], from others: [Float]) async throws -> [Float]? {
        var found: [Float] = []
        return try await EchoRemover().clean(SampleSource(me), from: SampleSource(others)) { found += $0 } ? found : nil
    }

    @Test func theOthersGoAndMyVoiceStays() async throws {
        let echo = MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3)
        let found = try #require(try await clean(MadeVoice.add(mine, echo), from: theirs))
        #expect(found.count == mine.count)
        for part in [2.0..<7, 14.5..<16.5] { #expect(MadeVoice.level(found, part) < MadeVoice.level(echo, part) - 25) }
        let rest = zip(found, mine).map { $0 - $1 }
        for part in [9.5..<12.5, 17.5..<19.5] { #expect(MadeVoice.level(rest, part) < MadeVoice.level(mine, part) - 10) }
    }

    @Test func anEchoThatMovesIsFollowed() async throws {
        let (first, second) = (MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3), MadeVoice.echo(of: theirs, delay: 5_200, level: 0.5, seed: 4))
        let half = theirs.count / 2
        let echo = Array(first[..<half] + second[half...])
        let found = try #require(try await clean(echo, from: theirs))
        for part in [2.0..<7, 15.0..<21] { #expect(MadeVoice.level(found, part) < MadeVoice.level(echo, part) - 20) }
    }

    @Test func withoutAnEchoNothingIsChanged() async throws {
        #expect(try await clean(mine, from: theirs) == nil)
        #expect(try await clean(mine, from: [Float](repeating: 0, count: mine.count)) == nil)
        #expect(try await clean([], from: []) == nil)
    }

    @Test func aSilencedPartStaysSilent() async throws {
        var me = MadeVoice.add(mine, MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3))
        let silenced = 4 * 16_000..<6 * 16_000
        for index in silenced { me[index] = 0 }
        let found = try #require(try await clean(me, from: theirs))
        #expect(found[silenced].allSatisfy { $0 == 0 })
        #expect(MadeVoice.level(found, 6.2..<7.8) < MadeVoice.level(me, 6.2..<7.8) - 20)
    }

    @Test func piecesJoinWithoutASeam() async throws {
        let theirs = MadeVoice.talk([1..<20, 40..<75], seconds: 80, seed: 5)
        let mine = MadeVoice.talk([24..<36, 58..<63], seconds: 80, seed: 6)
        let echo = MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3)
        let found = try #require(try await clean(MadeVoice.add(mine, echo), from: theirs))
        #expect(found.count == mine.count)
        let rest = zip(found, mine).map { $0 - $1 }
        #expect(MadeVoice.level(rest, 59.9..<60.1) < MadeVoice.level(mine, 58..<63) - 10)
    }

    @Test func itCanBeStopped() async {
        let (me, others) = (MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3), theirs)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await EchoRemover().clean(SampleSource(me), from: SampleSource(others)) { _ in }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

private actor Ear: MeetingListener {
    private(set) var heard: Set<String> = []
    private var levels: [Float] = []

    func voice(in sound: MeetingSound) throws -> [Float] {
        heard.insert(sound.url.deletingPathExtension().lastPathComponent)
        return try MeetingWriter.levels(of: sound).map { $0 > -35 ? 0.95 : 0.01 }
    }

    func hear(_ range: Range<Int>, of sound: MeetingSound) -> HeardPiece? {
        HeardPiece(start: Double(range.lowerBound) / Sound.rate, end: Double(range.upperBound) / Sound.rate, text: "كلام")
    }
}

struct EchoWritingTests {
    private func write(headphones: Bool?) async throws -> (heard: Set<String>, mine: [Meeting.Line], isOriginalKept: Bool, names: [String]) {
        let folder = TestFolder()
        let theirs = MadeVoice.talk([1..<8], seconds: 16, seed: 1)
        let me = MadeVoice.add(MadeVoice.talk([10..<14], seconds: 16, seed: 2), MadeVoice.echo(of: theirs, delay: 1_500, level: 0.8, seed: 3))
        var meeting = Meeting(title: "Made", started: .now)
        meeting.usedHeadphones = headphones
        let files = folder.files(meeting.id)
        let recorder = try MeetingRecorder(files: files, now: { 16 })
        for (track, sound) in [(Track.me, me), (.others, theirs)] {
            recorder.append(Chunk(samples: sound, rate: Sound.rate, time: 16), to: track)
        }
        _ = recorder.finish("person")
        let before = try Data(contentsOf: files.sound(.me))
        let ear = Ear()
        let done = try await MeetingWriter(listener: ear).write(meeting, from: files, clean: { $0 }, waitForTurn: {}) { _, _ in }
        return try await (
            ear.heard, done.lines.filter { $0.track == .me }, Data(contentsOf: files.sound(.me)) == before,
            FileManager.default.contentsOfDirectory(atPath: files.audio.path).sorted()
        )
    }

    @Test(arguments: [false, nil]) func onSpeakersTheEchoIsNotWritten(headphones: Bool?) async throws {
        let found = try await write(headphones: headphones)
        #expect(found.heard == ["me.clean", "others"])
        #expect(!found.mine.isEmpty && found.mine.allSatisfy { $0.start > 9 })
        #expect(found.isOriginalKept)
        #expect(found.names == ["events.log", "me.sound", "others.sound"])
    }

    @Test func withHeadphonesTheSoundIsLeftAsItIs() async throws {
        let found = try await write(headphones: true)
        #expect(found.heard == ["me", "others"])
        #expect(found.mine.contains { $0.start < 8 })
    }

    @Test func aHalfWrittenCleanSoundIsMadeAgain() async throws {
        let folder = TestFolder()
        let files = folder.files()
        let call = try TestCall(files)
        call.run(2)
        call.recorder.finish("person")
        try Data("half".utf8).write(to: files.audio.appending(path: "me.clean.sound"))
        #expect(try await files.withoutEcho {}.sampleCount == 32_000)
    }
}

struct RepeatedLinesTests {
    private func kept(_ mine: String, at time: Range<Double>, theirs: String, at place: Range<Double>, talking: [Range<Double>]? = nil) throws -> Bool {
        let lines = [
            Meeting.Line(id: 1, track: .others, start: place.lowerBound, end: place.upperBound, text: theirs),
            Meeting.Line(id: 2, track: .me, start: time.lowerBound, end: time.upperBound, text: mine),
        ]
        let me = SampleSource(MadeVoice.talk([time], seconds: 20, seed: 1))
        let others = SampleSource(MadeVoice.talk(talking ?? [place], seconds: 20, seed: 2))
        let found = try RepeatedLines().remove(from: lines, me: me, others: others)
        #expect(found.contains { $0.track == .others })
        return found.contains { $0.track == .me }
    }

    @Test func theSameWordsAtTheSameTimeAreKeptForTheOthersOnly() throws {
        #expect(try !kept("The server was slow yesterday", at: 2.2..<5.2, theirs: "The server was slow yesterday.", at: 2..<5))
        #expect(try !kept("مشكله الصور لسه موجوده في البرنامج", at: 2.2..<5.2, theirs: "مشكلة الصور لسه موجودة في البرنامج", at: 2..<5))
        #expect(try !kept("the backup ran twice last night", at: 6.3..<9.2, theirs: "The server was slow because the backup ran twice last night", at: 2..<9))
    }

    @Test(arguments: ["تمام", "okay", "Yes, sure.", "ماشي يا جماعة"]) func aShortReplyIsNeverDropped(reply: String) throws {
        #expect(try kept(reply, at: 2.2..<3.2, theirs: reply, at: 2..<3))
        #expect(try kept(reply, at: 4..<5, theirs: "\(reply) نبدأ بالأرقام بتاعة الأسبوع اللي فات", at: 2..<8))
    }

    @Test func sayingItAfterThemIsKept() throws {
        let text = "The meeting is on Tuesday at four"
        #expect(try kept(text, at: 5.4..<8.4, theirs: text, at: 2..<5))
        #expect(try kept(text, at: 5.4..<8.4, theirs: "\(text). We will start with the numbers", at: 2..<11, talking: [2..<5, 8.5..<11]))
    }

    @Test func otherWordsOrMoreWordsAreKept() throws {
        let theirs = "We can send twelve boxes on Monday"
        #expect(try kept("We can send fourteen boxes on Sunday", at: 2.2..<5.2, theirs: theirs, at: 2..<5))
        #expect(try kept("\(theirs) but I need the address first", at: 2.2..<5.2, theirs: theirs, at: 2..<5))
    }
}
