import Accelerate
import EhkiEngines
import Foundation

struct EchoRemover: Sendable {
    static let block = 256
    static let size = 512

    private static let partitions = 20
    private static let lead = 320
    private static let chunk = 3_750 * block
    private static let margin = 375 * block

    func clean(
        _ me: some AudioSource, from others: some AudioSource, betweenParts: () async throws -> Void = {}, write: ([Float]) throws -> Void
    ) async throws -> Bool {
        let count = try me.sampleCount
        let delays = try await EchoDelays().find(in: me, from: others, betweenParts: betweenParts)
        guard !delays.isEmpty else { return false }
        let filter = EchoFilter(partitions: Self.partitions)
        for start in stride(from: 0, to: count, by: Self.chunk) {
            try await betweenParts()
            try Task.checkCancellation()
            let end = min(count, start + Self.chunk)
            let first = max(0, start - Self.margin)
            let blocks = (min(count, end + Self.margin) - first + Self.block - 1) / Self.block
            let mine = try Self.samples(of: me, from: first, count: blocks * Self.block)
            var echoes: [[Float]] = []
            for delay in EchoDelays.choose(from: delays, in: first..<first + blocks * Self.block) {
                let before = Self.partitions * Self.block
                let theirs = try Self.samples(of: others, from: first - delay + Self.lead - before, count: blocks * Self.block + before)
                guard theirs.contains(where: { abs($0) > 1e-4 }) else { continue }
                echoes += filter.echoes(in: mine, of: theirs)
            }
            let clean = echoes.isEmpty ? mine : EchoSuppressor().clean(mine, echoes: echoes)
            try autoreleasepool { try write(Array(clean[start - first..<end - first])) }
        }
        return true
    }

    static func samples(of source: some AudioSource, from start: Int, count: Int) throws -> [Float] {
        let before = min(count, max(0, -start))
        let found = try [Float](repeating: 0, count: before) + autoreleasepool {
            try start + count > 0 ? source.samples(in: max(0, start)..<start + count) : []
        }
        return found + [Float](repeating: 0, count: count - found.count)
    }
}

struct EchoDelays {
    struct Found: Equatable {
        var middle: Int
        var delay: Int
    }

    static let window = 131_072
    private static let range = -800...16_000
    private static let nearby = 128
    private static let most = 3
    private static let clearest: Float = 12

    func find(in me: some AudioSource, from others: some AudioSource, betweenParts: () async throws -> Void) async throws -> [Found] {
        let count = try min(me.sampleCount, others.sampleCount)
        let transform = Transform(Self.window)
        let step = Self.window / 2
        var recent: [[Float]?] = [nil, nil, nil]
        var found: [Found] = []
        for start in stride(from: 0, to: count + step, by: step) {
            if (start / step).isMultiple(of: 16) { try await betweenParts() }
            try Task.checkCancellation()
            recent.removeFirst()
            recent.append(start < count ? try likeness(
                EchoRemover.samples(of: me, from: start, count: Self.window), EchoRemover.samples(of: others, from: start, count: Self.window), transform
            ) : nil)
            let waves = recent.compactMap(\.self)
            guard recent[1] != nil, let first = waves.first else { continue }
            let wave = waves.dropFirst().reduce(first) { vDSP.add($0, $1) }
            let (place, peak) = vDSP.indexOfMaximum(wave)
            guard peak > Self.clearest * vDSP.rootMeanSquare(wave) else { continue }
            found.append(Found(middle: start - step + Self.window / 2, delay: Int(place) + Self.range.lowerBound))
        }
        return found
    }

    private func likeness(_ me: [Float], _ others: [Float], _ transform: Transform) -> [Float]? {
        guard vDSP.rootMeanSquare(others) > 1e-4, vDSP.rootMeanSquare(me) > 1e-5 else { return nil }
        let (mine, theirs) = (transform.forward(me), transform.forward(others))
        let hertz = Float(Sound.rate) / Float(Self.window)
        let band = Int(200 / hertz)..<Int(7_000 / hertz)
        let (a, b, c, d) = (mine.real[band], mine.imaginary[band], theirs.real[band], theirs.imaginary[band])
        let real = vDSP.add(multiplication: (a, c), multiplication: (b, d))
        let imaginary = vDSP.subtract(multiplication: (b, c), multiplication: (a, d))
        let size = vDSP.add(1e-12, vDSP.hypot(real, imaginary))
        var cross = Spectrum(Self.window / 2)
        cross.real.replaceSubrange(band, with: vDSP.divide(real, size))
        cross.imaginary.replaceSubrange(band, with: vDSP.divide(imaginary, size))
        let wave = transform.inverse(cross)
        return Array(wave[(Self.window + Self.range.lowerBound)...]) + wave[...Self.range.upperBound]
    }

    static func choose(from all: [Found], in range: Range<Int>) -> [Int] {
        var inside = all.filter { range.contains($0.middle) }
        if inside.isEmpty {
            func distance(_ found: Found) -> Int { max(range.lowerBound - found.middle, found.middle - range.upperBound) }
            inside = all.min { distance($0) < distance($1) }.map { [$0] } ?? []
        }
        var groups: [(delay: Int, count: Int)] = []
        for delay in inside.map(\.delay) {
            if let index = groups.firstIndex(where: { abs($0.delay - delay) <= nearby }) {
                groups[index] = (min(groups[index].delay, delay), groups[index].count + 1)
            } else {
                groups.append((delay, 1))
            }
        }
        return groups.sorted { $0.count > $1.count }.prefix(most).map(\.delay)
    }
}

struct Spectrum {
    var real: [Float]
    var imaginary: [Float]

    init(_ count: Int) {
        real = [Float](repeating: 0, count: count)
        imaginary = real
    }

    func power() -> [Float] { vDSP.add(vDSP.square(real), vDSP.square(imaginary)) }
}

final class Transform {
    let size: Int
    private let forwardSetup: OpaquePointer
    private let inverseSetup: OpaquePointer
    private var even: [Float]
    private var odd: [Float]
    private var outEven: [Float]
    private var outOdd: [Float]

    init(_ size: Int) {
        self.size = size
        forwardSetup = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(size), .FORWARD)!
        inverseSetup = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(size), .INVERSE)!
        even = [Float](repeating: 0, count: size / 2)
        (odd, outEven, outOdd) = (even, even, even)
    }

    deinit {
        vDSP_DFT_DestroySetup(forwardSetup)
        vDSP_DFT_DestroySetup(inverseSetup)
    }

    func forward(_ samples: [Float]) -> Spectrum {
        var found = Spectrum(size / 2)
        found.real.withUnsafeMutableBufferPointer { real in
            found.imaginary.withUnsafeMutableBufferPointer { imaginary in
                samples.withUnsafeBufferPointer { forward($0.baseAddress!, real.baseAddress!, imaginary.baseAddress!) }
            }
        }
        return found
    }

    func inverse(_ spectrum: Spectrum) -> [Float] {
        var samples = [Float](repeating: 0, count: size)
        samples.withUnsafeMutableBufferPointer { inverse(spectrum.real, spectrum.imaginary, $0.baseAddress!) }
        return samples
    }

    func forward(_ samples: UnsafePointer<Float>, _ real: UnsafeMutablePointer<Float>, _ imaginary: UnsafeMutablePointer<Float>) {
        let half = vDSP_Length(size / 2)
        var zero: Float = 0
        vDSP_vsadd(samples, 2, &zero, &even, 1, half)
        vDSP_vsadd(samples + 1, 2, &zero, &odd, 1, half)
        vDSP_DFT_Execute(forwardSetup, even, odd, real, imaginary)
        var scale: Float = 0.5
        vDSP_vsmul(real, 1, &scale, real, 1, half)
        vDSP_vsmul(imaginary, 1, &scale, imaginary, 1, half)
        (real[0], imaginary[0]) = (0, 0)
    }

    func inverse(_ real: UnsafePointer<Float>, _ imaginary: UnsafePointer<Float>, _ samples: UnsafeMutablePointer<Float>) {
        let half = vDSP_Length(size / 2)
        vDSP_DFT_Execute(inverseSetup, real, imaginary, &outEven, &outOdd)
        var scale = 1 / Float(size)
        vDSP_vsmul(outEven, 1, &scale, samples, 2, half)
        vDSP_vsmul(outOdd, 1, &scale, samples + 1, 2, half)
    }
}

struct EchoFilter {
    private static let block = EchoRemover.block
    private static let bins = EchoRemover.block
    private static let constrainedEvery = 4

    private static let keeps: Float = 0.9998
    private static let kept = keeps * keeps
    private static let length = vDSP_Length(bins)
    private static let leastDoubt: Float = 1e-3

    let partitions: Int

    func echoes(in me: [Float], of theirs: [Float]) -> [[Float]] {
        let (block, bins) = (Self.block, Self.bins)
        let blocks = me.count / block
        let transform = Transform(EchoRemover.size)
        let spectra = blocks + partitions - 1
        let real = UnsafeMutablePointer<Float>.zeros(spectra * bins)
        let imaginary = UnsafeMutablePointer<Float>.zeros(spectra * bins)
        let power = UnsafeMutablePointer<Float>.zeros(spectra * bins)
        defer { for part in [real, imaginary, power] { part.deallocate() } }
        theirs.withUnsafeBufferPointer { samples in
            for index in 0..<spectra {
                let at = index * bins
                transform.forward(samples.baseAddress! + index * block, real + at, imaginary + at)
                var split = DSPSplitComplex(realp: real + at, imagp: imaginary + at)
                vDSP_zvmags(&split, 1, power + at, 1, vDSP_Length(bins))
            }
        }
        let pass = Pass(partitions: partitions, transform: transform, real: real, imaginary: imaginary, power: power)
        _ = pass.run(me, over: Array(0..<blocks))
        let back = pass.run(me, over: Array((0..<blocks).reversed()))
        return [back, pass.run(me, over: Array(0..<blocks))]
    }

    private final class Pass {
        let partitions: Int
        let transform: Transform
        let real: UnsafeMutablePointer<Float>
        let imaginary: UnsafeMutablePointer<Float>
        let power: UnsafeMutablePointer<Float>
        let weightReal: UnsafeMutablePointer<Float>
        let weightImaginary: UnsafeMutablePointer<Float>
        let doubt: UnsafeMutablePointer<Float>

        init(
            partitions: Int, transform: Transform, real: UnsafeMutablePointer<Float>, imaginary: UnsafeMutablePointer<Float>,
            power: UnsafeMutablePointer<Float>
        ) {
            (self.partitions, self.transform) = (partitions, transform)
            (self.real, self.imaginary, self.power) = (real, imaginary, power)
            weightReal = .zeros(partitions * bins)
            weightImaginary = .zeros(partitions * bins)
            doubt = .zeros(partitions * bins)
        }

        deinit { for part in [weightReal, weightImaginary, doubt] { part.deallocate() } }

        func run(_ me: [Float], over order: [Int]) -> [Float] {
            var echo = [Float](repeating: 0, count: me.count)
            let parts = (0..<8).map { _ in UnsafeMutablePointer<Float>.zeros(EchoRemover.size) }
            defer { for part in parts { part.deallocate() } }
            let (wave, spread, gain, size) = (parts[0], parts[1], parts[2], parts[3])
            var sum = DSPSplitComplex(realp: parts[4], imagp: parts[5])
            var error = DSPSplitComplex(realp: parts[6], imagp: parts[7])
            doubt.update(repeating: 1, count: partitions * bins)
            for (turn, index) in order.enumerated() {
                for part in [sum.realp, sum.imagp, spread] { vDSP_vclr(part, 1, length) }
                for part in 0..<partitions {
                    var (played, weight) = (played(part, at: index), weight(part))
                    vDSP_zvma(&played, 1, &weight, 1, &sum, 1, &sum, 1, length)
                    vDSP_vma(playedPower(part, at: index), 1, doubt + part * bins, 1, spread, 1, spread, 1, length)
                }
                transform.inverse(sum.realp, sum.imagp, wave)
                let isSilent = me.withUnsafeBufferPointer { me in
                    let mine = me.baseAddress! + index * block
                    echo.withUnsafeMutableBufferPointer { ($0.baseAddress! + index * block).update(from: wave + block, count: block) }
                    vDSP_vsub(wave + block, 1, mine, 1, wave + block, 1, length)
                    return UnsafeBufferPointer(start: mine, count: block).count { $0 == 0 } >= block / 4
                }
                guard !isSilent else { continue }
                vDSP_vclr(wave, 1, length)
                transform.forward(wave, error.realp, error.imagp)
                learn(from: index, turn: turn, error: &error, spread: spread, gain: gain, size: size, step: &sum, wave: wave)
            }
            return echo
        }

        private func learn(
            from index: Int, turn: Int, error: inout DSPSplitComplex, spread: UnsafeMutablePointer<Float>, gain: UnsafeMutablePointer<Float>,
            size: UnsafeMutablePointer<Float>, step: inout DSPSplitComplex, wave: UnsafeMutablePointer<Float>
        ) {
            var (half, least, one) = (Float(0.5), Float(1e-9), Float(1))
            vDSP_zvmags(&error, 1, size, 1, length)
            vDSP_vsma(spread, 1, &half, size, 1, size, 1, length)
            vDSP_vsadd(size, 1, &least, size, 1, length)
            vDSP_svdiv(&one, size, 1, spread, 1, length)
            var (keeps, kept, changed, shrinks) = (EchoFilter.keeps, EchoFilter.kept, 1 - EchoFilter.kept, -0.5 * EchoFilter.kept)
            var floor = EchoFilter.leastDoubt
            for part in 0..<partitions {
                var (played, weight) = (played(part, at: index), weight(part))
                let doubt = doubt + part * bins
                vDSP_vmul(doubt, 1, spread, 1, gain, 1, length)
                vDSP_zvmul(&played, 1, &error, 1, &step, 1, length, -1)
                vDSP_zrvmul(&step, 1, gain, 1, &step, 1, length)
                vDSP_vmul(gain, 1, playedPower(part, at: index), 1, gain, 1, length)
                vDSP_vsmsa(gain, 1, &shrinks, &kept, gain, 1, length)
                vDSP_vmul(doubt, 1, gain, 1, doubt, 1, length)
                vDSP_zvmags(&weight, 1, size, 1, length)
                vDSP_vsma(size, 1, &changed, doubt, 1, doubt, 1, length)
                vDSP_vthr(doubt, 1, &floor, doubt, 1, length)
                vDSP_zvadd(&weight, 1, &step, 1, &weight, 1, length)
                vDSP_vsmul(weight.realp, 1, &keeps, weight.realp, 1, length)
                vDSP_vsmul(weight.imagp, 1, &keeps, weight.imagp, 1, length)
                guard part % constrainedEvery == turn % constrainedEvery else { continue }
                transform.inverse(weight.realp, weight.imagp, wave)
                vDSP_vclr(wave + block, 1, length)
                transform.forward(wave, weight.realp, weight.imagp)
            }
        }

        private func played(_ part: Int, at index: Int) -> DSPSplitComplex {
            let from = (index + partitions - 1 - part) * bins
            return DSPSplitComplex(realp: real + from, imagp: imaginary + from)
        }

        private func playedPower(_ part: Int, at index: Int) -> UnsafeMutablePointer<Float> { power + (index + partitions - 1 - part) * bins }

        private func weight(_ part: Int) -> DSPSplitComplex {
            DSPSplitComplex(realp: weightReal + part * bins, imagp: weightImaginary + part * bins)
        }
    }
}

private extension UnsafeMutablePointer where Pointee == Float {
    static func zeros(_ count: Int) -> Self {
        let found = allocate(capacity: count)
        found.initialize(repeating: 0, count: count)
        return found
    }
}

struct EchoSuppressor {
    private static let strength: Float = 2
    private static let faintest: Float = 0.01
    private static let hop = EchoRemover.block
    private static let size = EchoRemover.size
    private static let edges = [1, 3, 5, 7, 9, 12, 15, 19, 23, 28, 34, 41, 50, 61, 75, 92, 113, 138, 169, 207, 256]
    private static let window: [Float] = (0..<size).map { sin(.pi * (Float($0) + 0.5) / Float(size)) }

    func clean(_ me: [Float], echoes: [[Float]]) -> [Float] {
        let frames = me.count / Self.hop + 1
        let silence = [Float](repeating: 0, count: Self.hop)
        let padded = silence + me + silence
        let all = echoes.map { silence + $0 + silence } + [[Float](repeating: 0, count: padded.count)]
        let transform = Transform(Self.size)
        var kept: [Spectrum] = []
        var removed: [[Float]] = []
        for frame in 0..<frames {
            let range = frame * Self.hop..<frame * Self.hop + Self.size
            let best = all.map { echo -> ([Float], Float, ArraySlice<Float>) in
                let rest = vDSP.subtract(padded[range], echo[range])
                return (rest, vDSP.sumOfSquares(rest), echo[range])
            }.min { $0.1 < $1.1 }!
            kept.append(transform.forward(vDSP.multiply(best.0, Self.window)))
            removed.append(transform.forward(vDSP.multiply(best.2, Self.window)).power())
        }
        suppress(&kept, removed)
        var clean = [Float](repeating: 0, count: padded.count)
        for frame in 0..<frames {
            let wave = vDSP.multiply(transform.inverse(kept[frame]), Self.window)
            for index in 0..<Self.size { clean[frame * Self.hop + index] += wave[index] }
        }
        return zip(me, clean[Self.hop...]).map { $0 == 0 ? 0 : $1 }
    }

    private func suppress(_ kept: inout [Spectrum], _ removed: [[Float]]) {
        let left = leaks(kept.map { $0.power() }, removed)
        var echo = [Float](repeating: 0, count: Self.hop)
        var before = echo
        for frame in kept.indices {
            let power = kept[frame].power()
            for bin in 1..<Self.hop {
                echo[bin] = max(removed[frame][bin] * left[bin], echo[bin] * 0.6)
                let noise = Self.strength * echo[bin] + 1e-12
                let ratio = 0.9 * before[bin] / noise + 0.1 * max(0, power[bin] / noise - 1)
                let gain = max(Self.faintest, ratio / (1 + ratio))
                kept[frame].real[bin] *= gain
                kept[frame].imaginary[bin] *= gain
                before[bin] = gain * gain * power[bin]
            }
        }
    }

    private func leaks(_ kept: [[Float]], _ removed: [[Float]]) -> [Float] {
        var found = [Float](repeating: 0, count: Self.hop)
        for (low, high) in zip(Self.edges, Self.edges.dropFirst()) {
            let echoes = removed.map { vDSP.sum($0[low..<high]) }
            let loud = vDSP.mean(echoes) * 0.5
            let ratios = zip(kept, echoes).filter { $1 > loud && $1 > 0 }.map { vDSP.sum($0[low..<high]) / $1 }.sorted()
            let leak = ratios.isEmpty ? 0 : min(1, ratios[ratios.count / 3])
            for bin in low..<high { found[bin] = leak }
        }
        return found
    }
}
