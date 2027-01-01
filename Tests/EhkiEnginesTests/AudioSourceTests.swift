import AVFAudio
import EhkiCore
import EhkiEngines
import Foundation
import Testing

struct AudioSourceTests {
    private func tone(rate: Double, channels: AVAudioChannelCount, seconds: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "ehki-\(UUID().uuidString).wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: channels, AVLinearPCMBitDepthKey: 16,
        ])
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * seconds)))
        buffer.frameLength = buffer.frameCapacity
        for index in 0..<Int(buffer.frameLength) {
            for channel in 0..<Int(channels) { buffer.floatChannelData![channel][index] = Self.wave(Double(index) / rate) }
        }
        try file.write(from: buffer)
        return url
    }

    private static func wave(_ time: Double) -> Float { Float(sin(time * 2 * .pi * 220) * 0.5) }

    @Test(arguments: [(16000.0, 1), (48000.0, 2), (44100.0, 1)]) func anyPartOfAFileIsReadInPlace(rate: Double, channels: Int) throws {
        let url = try tone(rate: rate, channels: AVAudioChannelCount(channels), seconds: 5)
        defer { try? FileManager.default.removeItem(at: url) }
        let source = AudioFileSource(url)
        #expect(try abs(source.sampleCount - 80000) <= 1)
        for start in [0, 16000, 33333, 72000] {
            let samples = try source.samples(in: start..<start + 8000)
            #expect(samples.count == 8000)
            let worst = samples.enumerated().dropFirst(50).dropLast(50).map { abs($1 - Self.wave(Double(start + $0) / 16000)) }.max() ?? 1
            #expect(worst < 0.05)
        }
    }

    @Test func partsPastTheEndAreShort() throws {
        let url = try tone(rate: 16000, channels: 1, seconds: 1)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try AudioFileSource(url).samples(in: 12000..<32000).count == 4000)
        #expect(try AudioFileSource(url).samples(in: 20000..<32000).isEmpty)
        #expect(SampleSource([1, 2, 3]).samples(in: 1..<9) == [2, 3])
    }

    @Test func aMissingFileIsAnError() {
        #expect(throws: (any Error).self) { try AudioFileSource(URL(filePath: "/no")).sampleCount }
    }
}
