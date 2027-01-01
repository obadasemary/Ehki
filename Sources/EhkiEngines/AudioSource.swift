import AVFAudio
import EhkiCore
import Foundation

public protocol AudioSource: Sendable {
    var sampleCount: Int { get throws }
    func samples(in range: Range<Int>) throws -> [Float]
}

public struct SampleSource: AudioSource {
    private let all: [Float]
    public var sampleCount: Int { all.count }

    public init(_ samples: [Float]) {
        all = samples
    }

    public func samples(in range: Range<Int>) -> [Float] {
        Array(all[range.clamped(to: 0..<all.count)])
    }
}

public struct AudioFileSource: AudioSource {
    private static let margin = 0.05
    private let url: URL

    public init(_ url: URL) {
        self.url = url
    }

    public var sampleCount: Int {
        get throws {
            let file = try AVAudioFile(forReading: url)
            return Int(Double(file.length) * Double(Audio.sampleRate) / file.processingFormat.sampleRate)
        }
    }

    public func samples(in range: Range<Int>) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let rate = file.processingFormat.sampleRate
        let first = max(0, Double(range.lowerBound) / Double(Audio.sampleRate) - Self.margin)
        let last = Double(range.upperBound) / Double(Audio.sampleRate) + Self.margin
        let from = min(file.length, AVAudioFramePosition(first * rate))
        let to = min(file.length, AVAudioFramePosition((last * rate).rounded(.up)))
        guard to > from, !range.isEmpty else { return [] }
        file.framePosition = from
        let mono = try Self.mono(file, frames: Int(to - from))
        let skipped = Double(range.lowerBound) - Double(from) * Double(Audio.sampleRate) / rate
        let all = rate == Double(Audio.sampleRate) ? mono : try Self.resampled(mono, from: rate)
        let start = min(all.count, Int(skipped.rounded()))
        return Array(all[start..<min(all.count, start + range.count)])
    }

    private static func mono(_ file: AVAudioFile, frames: Int) throws -> [Float] {
        var mono: [Float] = []
        mono.reserveCapacity(frames)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(frames)) else { return [] }
        while mono.count < frames {
            try file.read(into: buffer, frameCount: AVAudioFrameCount(frames - mono.count))
            let count = Int(buffer.frameLength)
            guard count > 0, let channels = buffer.floatChannelData else { break }
            let width = Int(buffer.format.channelCount)
            for index in 0..<count {
                mono.append((0..<width).reduce(Float(0)) { $0 + channels[$1][index] } / Float(width))
            }
        }
        return mono
    }

    private static func resampled(_ samples: [Float], from rate: Double) throws -> [Float] {
        guard let source = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let target = AVAudioFormat(standardFormatWithSampleRate: Double(Audio.sampleRate), channels: 1),
              let converter = AVAudioConverter(from: source, to: target),
              let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count)),
              let output = AVAudioPCMBuffer(
                  pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(samples.count) * Double(Audio.sampleRate) / rate) + 64
              )
        else { throw EngineError.cannotLoad("audio") }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = input
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            status.pointee = pending == nil ? .endOfStream : .haveData
            defer { pending = nil }
            return pending
        }
        if let failure { throw failure }
        return Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
    }
}
