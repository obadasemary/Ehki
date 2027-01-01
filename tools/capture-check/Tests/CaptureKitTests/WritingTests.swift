@testable import CaptureKit
import CoreAudio
import Foundation
import Testing

func scratch() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "capture-check-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

func chunks(_ samples: [Float], rate: Double, clock: Double = 1, from start: Double, size: Int = 480, jitter: Double = 0) -> [Chunk] {
    var noise = Noise(9)
    return stride(from: 0, to: samples.count, by: size).map { low in
        let shake = jitter == 0 ? 0 : Double.random(in: -jitter...jitter, using: &noise)
        return Chunk(samples: Array(samples[low..<min(low + size, samples.count)]), rate: rate, time: start + Double(low) / (rate * clock) + shake)
    }
}

@Suite struct WritingTests {
    @Test(arguments: [(48_000.0, 1.0002), (44_100.0, 0.9998), (24_000.0, 1.0), (16_000.0, 1.0001)])
    func clicksStayInPlaceWhenTheDeviceClockDrifts(rate: Double, clock: Double) throws {
        let url = try scratch().appending(path: "a.wav")
        let writer = try TrackWriter(url: url, origin: 1_000)
        let real = rate * clock
        var samples = [Float](repeating: 0, count: Int(real * 120))
        for second in 1..<120 {
            for offset in 0..<Int(rate / 1_000) { samples[Int(Double(second) * real) + offset] = 0.8 }
        }
        for chunk in chunks(samples, rate: rate, clock: clock, from: 1_000, jitter: 0.0005) { try writer.append(chunk) }
        #expect(try writer.finish(at: 1_120) == nil)
        #expect(writer.gaps.isEmpty)
        let sound = try WaveReader(url: url).read(from: 0, count: .max / 8)
        #expect(abs(sound.count - 120 * 16_000) <= 32)
        for second in [1, 30, 60, 90, 119] {
            let near = (second * 16_000 - 400)..<(second * 16_000 + 400)
            let peak = near.max { abs(sound[$0]) < abs(sound[$1]) }!
            #expect(abs(sound[peak]) > 0.3)
            #expect(abs(Double(peak) / 16_000 - Double(second)) < 0.002)
        }
        let drift = Double(writer.corrections) / 16_000 / writer.runSeconds * 1_000_000
        #expect(abs(drift + (clock - 1) * 1_000_000) < 40)
    }

    @Test func aHoleBecomesSilenceOfTheSameLength() throws {
        let url = try scratch().appending(path: "a.wav")
        let writer = try TrackWriter(url: url, origin: 0)
        let tone = [Float](repeating: 0.5, count: 48_000)
        for chunk in chunks(tone, rate: 48_000, from: 0.25) + chunks(tone, rate: 44_100, from: 3) { try writer.append(chunk) }
        _ = try writer.finish(at: 5)
        #expect(writer.gaps.count == 3)
        #expect(abs(writer.gaps[1].start - 1.25) < 0.001)
        #expect(abs(writer.gaps[1].length - 1.75) < 0.001)
        let file = try WaveReader(url: url)
        #expect(file.frames == 80_000)
        #expect(try file.seconds(1.3...2.9).allSatisfy { $0 == 0 })
        #expect(try file.seconds(3.1...3.9).allSatisfy { abs($0 - 0.5) < 0.05 })
    }

    @Test func overlappingAndEarlySoundIsNotDoubled() throws {
        let url = try scratch().appending(path: "a.wav")
        let writer = try TrackWriter(url: url, origin: 10)
        let tone = [Float](repeating: 0.5, count: 16_000)
        for chunk in chunks(tone, rate: 16_000, from: 9.5) + chunks(tone, rate: 16_000, from: 10.25) { try writer.append(chunk) }
        _ = try writer.finish(at: 11.25)
        #expect(try WaveReader(url: url).frames == 20_000)
    }

    @Test func threeQuietChannelsAreReadAndReported() throws {
        var format = AudioStreamBasicDescription(
            mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat, mBytesPerPacket: 12,
            mFramesPerPacket: 1, mBytesPerFrame: 12, mChannelsPerFrame: 3, mBitsPerChannel: 32, mReserved: 0
        )
        var data: [Float] = [0.3, 0, 0, 0.3, 0, 0]
        let chunk = data.withUnsafeMutableBytes { bytes in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 3, mDataByteSize: 24, mData: bytes.baseAddress))
            return Chunk(&list, format: format, time: 1)
        }
        #expect(chunk?.samples.count == 2)
        #expect(abs(chunk!.samples[0] - 0.1) < 0.0001)
        #expect(chunk?.channelLevels.count == 3)
        #expect(chunk?.channelLevels[1] == Audio.silence)
        format.mBitsPerChannel = 24
        format.mFormatFlags = 0
        format.mChannelsPerFrame = 1
        var bytes: [UInt8] = [0, 0, 0x40, 0, 0, 0xC0]
        let packed = bytes.withUnsafeMutableBytes { bytes in
            var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: 6, mData: bytes.baseAddress))
            return Chunk(&list, format: format, time: 1)
        }
        #expect(packed?.samples == [0.5, -0.5])
        var empty = AudioBufferList()
        #expect(Chunk(&empty, format: format, time: 1) == nil)
    }

    @Test func soundIsReadableBeforeTheFileIsClosed() throws {
        let url = try scratch().appending(path: "a.wav")
        let writer = try WaveWriter(url: url)
        try writer.write([0.1, 0.2, 0.3])
        #expect(try WaveReader(url: url).read(from: 0, count: 10) == [0.1, 0.2, 0.3])
        try writer.write([0.4])
        try writer.sync()
        #expect(try Data(contentsOf: url)[40..<44].elementsEqual([16, 0, 0, 0]))
    }
}

@Suite struct StoreTests {
    @Test func deletingRemovesEverythingAndChecks() throws {
        let store = Store(root: try scratch().appending(path: "Recordings"))
        for mode in Mode.allCases {
            let session = try store.create(SessionInfo(mode: mode))
            try Data(count: 100).write(to: session.track(.me))
        }
        #expect(store.sessions().count == 3)
        #expect(try store.deleteEverything().files == 6)
        #expect(!FileManager.default.fileExists(atPath: store.root.path))
        #expect(store.contents().files == 0)
        #expect(try store.deleteEverything().files == 0)
    }

    @Test func neverDeletesAFolderItDidNotMake() throws {
        let folder = try scratch()
        let precious = folder.appending(path: "precious.wav")
        try Data(count: 10).write(to: precious)
        #expect(throws: StoreError.notOurs) { try Store(root: folder).deleteEverything() }
        #expect(throws: StoreError.notOurs) { try Store(root: folder).create(SessionInfo(mode: .quiet)) }
        let link = try scratch().appending(path: "Recordings")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
        #expect(throws: StoreError.notOurs) { try Store(root: link).deleteEverything() }
        #expect(FileManager.default.fileExists(atPath: precious.path))
    }

    @Test func aLinkInsideIsRemovedWithoutTouchingItsTarget() throws {
        let precious = try scratch().appending(path: "precious.wav")
        try Data(count: 10).write(to: precious)
        let store = Store(root: try scratch().appending(path: "Recordings"))
        let session = try store.create(SessionInfo(mode: .quiet))
        try FileManager.default.createSymbolicLink(at: session.folder.appending(path: "x"), withDestinationURL: precious.deletingLastPathComponent())
        try store.deleteEverything()
        #expect(FileManager.default.fileExists(atPath: precious.path))
        #expect(!FileManager.default.fileExists(atPath: store.root.path))
    }
}

@Suite struct WordTests {
    @Test func spellingAndPunctuationDoNotCount() {
        #expect(Words.hits("لا استني مش يوم الحد", in: "لأ استنى، مش يوم الحد.") == 5)
        #expect(Words.hits("الفايل مسحت", in: "مسحت الفايل") == 1)
        #expect(Words.hits("", in: "كلمة") == 0)
        #expect(Words.sentences.count == 10)
    }
}

@Suite struct HearingTests {
    @Test func silenceCountsOnlyWhileSomethingPlays() {
        var watch = HearingWatch()
        for second in 0..<100 { #expect(watch.update(now: Double(second), playing: false, lastSound: nil) == nil) }
        var noticed: Double?
        for second in 100..<200 where watch.update(now: Double(second), playing: true, lastSound: nil) == .cannotHear { noticed = Double(second) }
        #expect(noticed == 145)
        #expect(watch.update(now: 201, playing: true, lastSound: 200.5) == .hearsAgain)
    }
}
