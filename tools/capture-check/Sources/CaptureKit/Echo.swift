import Accelerate
import Foundation

public struct Echo: Codable, Equatable, Sendable {
    public var windows: Int
    public var echoing: Int
    public var lag: Double
    public var level: Float?

    public var share: Double { windows == 0 ? 0 : Double(echoing) / Double(windows) }
}

public struct EchoMeter {
    public static let seconds = 4.0
    static let threshold = 0.1
    private static let lags = -800...12_800
    private static let long = 131_072
    private static let short = 2_048
    private let window = Int(seconds * Audio.rate)
    private let hann = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: short, isHalfWindow: false)

    public init() {}

    public func measure(_ pairs: [(me: [Float], others: [Float])]) -> Echo? {
        let pairs = pairs.filter { $0.me.count == window && $0.others.count == window }
        guard !pairs.isEmpty, let lag = lag(pairs) else { return nil }
        var echoing = 0
        var levels: [Float] = []
        for pair in pairs {
            let share = explained(pair.me, pair.others, lag: lag)
            guard share > Self.threshold else { continue }
            echoing += 1
            levels.append(Audio.decibels(Audio.rms(pair.me)) + 10 * log10(Float(share)))
        }
        levels.sort()
        return Echo(windows: pairs.count, echoing: echoing, lag: Double(lag) / Audio.rate, level: levels.isEmpty ? nil : levels[levels.count / 2])
    }

    private func lag(_ pairs: [(me: [Float], others: [Float])]) -> Int? {
        guard let forward = Spectrum(Self.long, .FORWARD), let back = Spectrum(Self.long, .INVERSE) else { return nil }
        var real = [Float](repeating: 0, count: Self.long)
        var imaginary = real
        for pair in pairs {
            let me = forward.run(pair.me)
            let others = forward.run(pair.others)
            for bin in 0..<Self.long {
                let r = me.real[bin] * others.real[bin] + me.imaginary[bin] * others.imaginary[bin]
                let i = me.imaginary[bin] * others.real[bin] - me.real[bin] * others.imaginary[bin]
                let size = (r * r + i * i).squareRoot()
                guard size > 1e-12 else { continue }
                real[bin] += r / size
                imaginary[bin] += i / size
            }
        }
        let wave = back.run(real, imaginary).real
        return Self.lags.max { wave[($0 + Self.long) % Self.long] < wave[($1 + Self.long) % Self.long] }
    }

    private func explained(_ me: [Float], _ others: [Float], lag: Int) -> Double {
        guard let forward = Spectrum(Self.short, .FORWARD) else { return 0 }
        let shift = lag - 64
        let half = Self.short / 2
        var cross = [(Double, Double)](repeating: (0, 0), count: half)
        var mine = [Double](repeating: 0, count: half)
        var theirs = mine
        var start = max(0, -shift)
        while start + Self.short <= others.count, start + shift + Self.short <= me.count {
            let a = forward.run(vDSP.multiply(me[start + shift..<start + shift + Self.short], hann))
            let b = forward.run(vDSP.multiply(others[start..<start + Self.short], hann))
            for bin in 1..<half {
                let (ar, ai, br, bi) = (Double(a.real[bin]), Double(a.imaginary[bin]), Double(b.real[bin]), Double(b.imaginary[bin]))
                cross[bin].0 += ar * br + ai * bi
                cross[bin].1 += ai * br - ar * bi
                mine[bin] += ar * ar + ai * ai
                theirs[bin] += br * br + bi * bi
            }
            start += half
        }
        var total = 0.0
        var echo = 0.0
        for bin in 10..<half {
            total += mine[bin]
            guard theirs[bin] > 0 else { continue }
            echo += (cross[bin].0 * cross[bin].0 + cross[bin].1 * cross[bin].1) / theirs[bin]
        }
        return total > 0 ? echo / total : 0
    }
}

private final class Spectrum {
    private let setup: OpaquePointer
    private let count: Int

    init?(_ count: Int, _ direction: vDSP_DFT_Direction) {
        guard let setup = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(count), direction) else { return nil }
        self.setup = setup
        self.count = count
    }

    deinit { vDSP_DFT_DestroySetup(setup) }

    func run(_ real: [Float], _ imaginary: [Float] = []) -> (real: [Float], imaginary: [Float]) {
        let inReal = real + [Float](repeating: 0, count: count - real.count)
        let inImaginary = imaginary + [Float](repeating: 0, count: count - imaginary.count)
        var outReal = [Float](repeating: 0, count: count)
        var outImaginary = outReal
        vDSP_DFT_Execute(setup, inReal, inImaginary, &outReal, &outImaginary)
        return (outReal, outImaginary)
    }
}
