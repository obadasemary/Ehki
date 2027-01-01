import CoreAudio
import Foundation

public enum Audio {
    public static let rate = 16_000.0
    public static let silence: Float = -120

    public static func decibels(_ rms: Float) -> Float {
        rms > 0 ? max(silence, 20 * log10(rms)) : silence
    }

    public static func rms(_ samples: some Collection<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        return Float((samples.reduce(0.0) { $0 + Double($1) * Double($1) } / Double(samples.count)).squareRoot())
    }
}

public enum Track: String, Codable, Sendable, CaseIterable {
    case me
    case others
}

public struct Chunk: Sendable {
    public var samples: [Float]
    public var rate: Double
    public var time: Double
    public var channelLevels: [Float]

    public init(samples: [Float], rate: Double, time: Double, channelLevels: [Float] = []) {
        self.samples = samples
        self.rate = rate
        self.time = time
        self.channelLevels = channelLevels
    }

    public init?(_ list: UnsafePointer<AudioBufferList>, format: AudioStreamBasicDescription, time: Double) {
        let channels = Int(format.mChannelsPerFrame)
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        let split = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let float = format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let bytes = Int(format.mBitsPerChannel) / 8
        guard format.mFormatID == kAudioFormatLinearPCM, channels > 0, format.mSampleRate > 0, time.isFinite,
              float ? bytes == 4 : (2...4).contains(bytes),
              format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0,
              let first = buffers.first, first.mData != nil,
              buffers.count >= (split ? channels : 1)
        else { return nil }
        let frames = Int(first.mDataByteSize) / bytes / (split ? 1 : channels)
        guard frames > 0 else { return nil }
        var mix = [Float](repeating: 0, count: frames)
        var levels = [Float](repeating: 0, count: channels)
        for channel in 0..<channels {
            let buffer = buffers[split ? channel : 0]
            guard let data = buffer.mData, Int(buffer.mDataByteSize) >= frames * bytes * (split ? 1 : channels) else { return nil }
            let step = split ? 1 : channels
            let offset = split ? 0 : channel
            var power = 0.0
            for frame in 0..<frames {
                let index = frame * step + offset
                let value: Float = if float {
                    data.assumingMemoryBound(to: Float.self)[index]
                } else if bytes == 2 {
                    Float(data.assumingMemoryBound(to: Int16.self)[index]) / 32_768
                } else if bytes == 3 {
                    Self.small(data + index * 3)
                } else {
                    Float(data.assumingMemoryBound(to: Int32.self)[index]) / 2_147_483_648
                }
                guard value.isFinite else { return nil }
                mix[frame] += value / Float(channels)
                power += Double(value) * Double(value)
            }
            levels[channel] = Audio.decibels(Float((power / Double(frames)).squareRoot()))
        }
        self.init(samples: mix, rate: format.mSampleRate, time: time, channelLevels: levels)
    }

    private static func small(_ data: UnsafeMutableRawPointer) -> Float {
        let low = UInt32(data.load(as: UInt8.self)) << 8
        let middle = UInt32(data.load(fromByteOffset: 1, as: UInt8.self)) << 16
        let high = UInt32(data.load(fromByteOffset: 2, as: UInt8.self)) << 24
        return Float(Int32(bitPattern: low | middle | high)) / 2_147_483_648
    }
}
