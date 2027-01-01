import Foundation

public struct Noise: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    public mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    public mutating func speech(seconds: Double, rate: Double, level: Float) -> [Float] {
        var low: Float = 0
        var samples = (0..<Int(seconds * rate)).map { index -> Float in
            low = low * 0.7 + Float.random(in: -1...1, using: &self)
            let beat = 0.55 + 0.45 * sin(2 * Double.pi * 3 * Double(index) / rate)
            return low * Float(beat)
        }
        let scale = pow(10, level / 20) / max(Audio.rms(samples), 1e-9)
        for index in samples.indices { samples[index] *= scale }
        return samples
    }
}

public final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Double
    public init(_ value: Double = 1_000) { self.value = value }
    public var now: Double { lock.withLock { value } }
    public func move(to time: Double) { lock.withLock { value = time } }
}
