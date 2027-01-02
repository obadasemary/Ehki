@testable import EhkiMeetings
import Foundation
import Testing

struct RecorderTests {
    private let folder = TestFolder()

    @Test func bothTracksAreKeptOnOneClock() throws {
        let call = try TestCall(folder.files())
        call.run(10)
        #expect(abs(call.recorder.finish("person") - 10) < 0.01)
        for track in Track.allCases {
            #expect(try abs(call.files.read(track).sampleCount - 160_000) < 20)
            #expect(try abs(call.level(track, 1..<9) - 0.141) < 0.01)
        }
        #expect(call.files.events().last?.kind == .ended)
    }

    @Test func aTrackThatStartsLateKeepsItsPlace() throws {
        let call = try TestCall(folder.files())
        call.run(3, others: nil)
        call.run(3)
        call.recorder.finish("person")
        #expect(try call.level(.others, 0..<2.95) == 0)
        #expect(try call.level(.others, 3.1..<5.9) > 0.1)
    }

    @Test func nothingReadableIsWrittenToDisk() throws {
        let call = try TestCall(folder.files())
        call.run(3)
        call.recorder.finish("person")
        let sound = try Data(contentsOf: call.files.sound(.me))
        #expect(Set(sound).count == 256)
        let other = MeetingFiles(folder: call.files.folder, meeting: call.files.meeting, key: TestFolder().key)
        #expect(try other.read(.me).samples(in: 0..<16_000).allSatisfy { $0 == 0 })
        #expect(other.events().isEmpty)
        #expect(try !String(decoding: Data(contentsOf: call.files.log), as: UTF8.self).contains("ended"))
        let values = try call.files.audio.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
        let mode = try FileManager.default.attributesOfItem(atPath: call.files.sound(.me).path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func withoutStoppingLessThanTwoSecondsAreMissing() throws {
        let call = try TestCall(folder.files())
        call.run(20)
        for track in Track.allCases {
            let kept = try Double(call.files.read(track).sampleCount) / Sound.rate
            #expect(kept > 18 && kept <= 20)
        }
        #expect(call.files.length() > 18)
    }

    @Test(arguments: [1, 3, 20, 20_000]) func aBrokenEndIsLeftOut(missing: Int) throws {
        let call = try TestCall(folder.files())
        call.run(5)
        call.recorder.finish("person")
        let file = call.files.sound(.me)
        let data = try Data(contentsOf: file)
        try data.dropLast(missing).write(to: file)
        let kept = try call.files.read(.me).sampleCount
        #expect(kept == 64_000)
        #expect(try call.level(.me, 0..<4) > 0.1)
    }

    @Test func anHourIsReadInPlace() throws {
        let files = folder.files()
        try files.prepare()
        let writer = try SoundWriter(url: files.sound(.me), records: files.records("me"))
        for second in 0..<100 { try writer.write([Float](repeating: Float(second) / 200, count: 16_000)) }
        try writer.write([Float](repeating: 0.75, count: 100))
        try writer.close()
        #expect(try files.read(.me).sampleCount == 1_600_100)
        #expect(try files.read(.me).samples(in: 1_055_999..<1_056_001) == [0.32495117, 0.33007812])
        #expect(try files.read(.me).samples(in: 1_600_050..<1_700_000) == [Float](repeating: 0.75, count: 50))
        #expect(try files.read(.me).samples(in: 2_000_000..<2_000_001).isEmpty)
    }

    @Test func dictationIsSilentOnlyInMyTrack() throws {
        let call = try TestCall(folder.files())
        call.run(5)
        call.recorder.dictating(true)
        call.run(4)
        call.recorder.dictating(false)
        call.run(5)
        call.recorder.finish("person")
        #expect(try call.level(.me, 4.75..<9.25) == 0)
        #expect(try call.level(.me, 0..<4.65) > 0.1)
        #expect(try call.level(.me, 9.35..<13.9) > 0.1)
        #expect(try call.level(.others, 4.75..<9.25) > 0.1)
        let marks = MeetingRules.trial.marks(from: call.files.events(), length: 14)
        #expect(marks.count == 1 && marks[0].kind == .dictation && abs(marks[0].start - 5) < 0.1 && abs(marks[0].end - 9) < 0.1)
    }

    @Test func dictationIsNeverOnDiskEvenIfTheAppDies() throws {
        let call = try TestCall(folder.files())
        call.run(5)
        call.recorder.dictating(true)
        call.run(6)
        #expect(try call.level(.me, 4.75..<9) == 0)
        #expect(try call.files.read(.me).sampleCount >= 9 * 16_000)
        let marks = MeetingRules.trial.marks(from: call.files.events(), length: call.files.length())
        #expect(marks.map(\.kind) == [.dictation])
    }

    @Test func twoQuickDictationsAreBothSilent() throws {
        let call = try TestCall(folder.files())
        call.run(3)
        for _ in 0..<2 {
            call.recorder.dictating(true)
            call.run(1)
            call.recorder.dictating(false)
            call.run(0.2)
        }
        call.run(3)
        call.recorder.finish("person")
        #expect(try call.level(.me, 2.75..<5.45) == 0)
        #expect(try call.level(.me, 5.6..<8) > 0.1)
    }

    @Test func aPauseIsNotRecordedAndBothTracksStayTogether() throws {
        let call = try TestCall(folder.files())
        call.run(4, me: 0.1, others: 0.1)
        call.recorder.pause()
        call.recorder.settle()
        #expect(call.recorder.state.isPaused)
        call.run(1, me: 0.9, others: 0.9)
        call.skip(60)
        call.recorder.resume()
        call.run(4, me: 0.4, others: 0.4)
        #expect(abs(call.recorder.finish("person") - 8) < 0.01)
        for track in Track.allCases {
            #expect(try abs(call.files.read(track).sampleCount - 128_000) < 40)
            #expect(try abs(call.level(track, 0.5..<3.9) - 0.0707) < 0.005)
            #expect(try abs(call.level(track, 4.1..<7.9) - 0.283) < 0.02)
        }
        let marks = MeetingRules.trial.marks(from: call.files.events(), length: 8)
        #expect(marks.map(\.kind) == [.pause])
        #expect(abs(marks[0].end - marks[0].start - 61) < 0.1)
    }

    @Test func stoppingWhilePausedKeepsWhatWasRecorded() throws {
        let call = try TestCall(folder.files())
        call.run(4)
        call.recorder.pause("sleep")
        call.skip(100)
        #expect(abs(call.recorder.finish("person") - 4) < 0.01)
        #expect(call.files.events().contains { $0.kind == .paused && $0.note == "sleep" })
    }

    @Test func anEmptyOtherSideIsNoticedWhileAnotherAppPlays() throws {
        let call = try TestCall(folder.files())
        call.run(40, others: 0)
        #expect(!call.recorder.state.cannotHearOthers)
        call.run(10, others: 0)
        #expect(call.recorder.state.cannotHearOthers)
        call.run(2)
        #expect(!call.recorder.state.cannotHearOthers)
        call.recorder.finish("person")
        let marks = MeetingRules.trial.marks(from: call.files.events(), length: 52)
        #expect(marks.map(\.kind) == [.cannotHear])
        #expect(marks[0].start < 2 && marks[0].end > 49)
    }

    @Test func aQuietMacIsNotAProblem() throws {
        let call = try TestCall(folder.files())
        call.run(60, others: nil, playing: false)
        #expect(!call.recorder.state.cannotHearOthers)
        call.recorder.finish("person")
        #expect(MeetingRules.trial.marks(from: call.files.events(), length: 60).isEmpty)
    }

    @Test func aSilentMicrophoneIsNoticed() throws {
        let call = try TestCall(folder.files())
        call.run(5)
        #expect(!call.recorder.state.isMicrophoneSilent)
        call.run(16, me: 0)
        #expect(call.recorder.state.isMicrophoneSilent)
        call.run(1)
        #expect(!call.recorder.state.isMicrophoneSilent)
    }

    @Test func aLostMicrophoneIsMarkedOnce() throws {
        let call = try TestCall(folder.files())
        call.run(15)
        call.recorder.add(CaptureEvent(.interrupted, track: .me, note: "device-lost"))
        call.run(4, me: nil)
        call.recorder.add(CaptureEvent(.recovered, track: .me))
        call.run(5)
        call.recorder.finish("person")
        let marks = MeetingRules.trial.marks(from: call.files.events(), length: 24)
        #expect(marks.count == 1 && marks[0].kind == .lost && marks[0].track == .me)
        #expect(try call.level(.me, 15.1..<18.9) == 0)
        #expect(try call.level(.me, 19.1..<23.9) > 0.1)
    }

    @Test func aFullDiskStopsTheRecording() throws {
        let call = try TestCall(folder.files(), freeSpace: { 1000 })
        call.run(12)
        #expect(call.recorder.state.failure == .diskFull)
        call.recorder.finish("person")
        #expect(call.files.length() > 9)
    }

    @Test func changingTheRateKeepsTheClock() throws {
        let call = try TestCall(folder.files())
        call.run(5)
        call.run(5, rate: (24_000, 48_000))
        call.recorder.finish("person")
        for track in Track.allCases { #expect(try abs(call.files.read(track).sampleCount - 160_000) < 40) }
    }

    @Test func aSlowClockDoesNotDrift() throws {
        let clock = TestClock()
        let files = folder.files()
        let recorder = try MeetingRecorder(files: files, now: { clock.now })
        let silence = [Float](repeating: 0.1, count: 320)
        for index in 0..<30_000 {
            recorder.append(Chunk(samples: silence, rate: 16_000, time: 1000 + Double(index) * 0.02 * 1.0001), to: .me)
        }
        clock.move(to: 1000 + 600 * 1.0001)
        recorder.finish("person")
        #expect(try abs(files.read(.me).sampleCount - Int(600 * 1.0001 * 16_000)) < 200)
        #expect(!files.events().contains { $0.kind == .gap && $0.track == .me })
    }
}
