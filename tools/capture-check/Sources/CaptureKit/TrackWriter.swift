import AVFAudio

public struct Gap: Codable, Equatable, Sendable {
    public var start: Double
    public var length: Double
    public var end: Double { start + length }

    public init(start: Double, length: Double) {
        self.start = start
        self.length = length
    }
}

public final class TrackWriter {
    private struct Run {
        var rate: Double
        var converter: AVAudioConverter?
        var inputFrames = 0
        var outputFrames = 0
        var expected: Double
        var error = 0.0
        var skip = 0
    }

    static let tolerance = 0.03
    private static let sample = 1 / Audio.rate
    private let file: WaveWriter
    private let origin: Double
    private var run: Run?
    public private(set) var gaps: [Gap] = []
    public private(set) var corrections = 0
    public private(set) var runSeconds = 0.0
    public var frames: Int { file.frames }

    public init(url: URL, origin: Double) throws {
        file = try WaveWriter(url: url)
        self.origin = origin
    }

    @discardableResult
    public func append(_ chunk: Chunk) throws -> Gap? {
        guard !chunk.samples.isEmpty, chunk.rate > 0, chunk.time.isFinite else { return nil }
        var gap: Gap?
        if let current = run, current.rate == chunk.rate, abs(chunk.time - current.expected) <= Self.tolerance {
            steady(chunk.time - current.expected)
        } else {
            try finishRun()
            gap = try startRun(chunk)
        }
        let seconds = Double(chunk.samples.count) / chunk.rate
        run!.expected += seconds
        run!.inputFrames += chunk.samples.count
        runSeconds += seconds
        try place(convert(chunk.samples, ending: false))
        return gap
    }

    public func finish(at time: Double) throws -> Gap? {
        try finishRun()
        let gap = try pad(to: Int(((time - origin) * Audio.rate).rounded()))
        try file.close()
        return gap
    }

    public func sync() throws { try file.sync() }

    private func steady(_ error: Double) {
        run!.error += (error - run!.error) * 0.05
        guard abs(run!.error) > Self.sample else { return }
        let step = run!.error > 0 ? 1 : -1
        run!.error -= Double(step) * Self.sample
        run!.expected += Double(step) * Self.sample
        run!.skip -= step
        corrections += step
    }

    private func startRun(_ chunk: Chunk) throws -> Gap? {
        var next = Run(rate: chunk.rate, expected: chunk.time)
        if chunk.rate != Audio.rate {
            guard let input = AVAudioFormat(standardFormatWithSampleRate: chunk.rate, channels: 1),
                  let output = AVAudioFormat(standardFormatWithSampleRate: Audio.rate, channels: 1),
                  let converter = AVAudioConverter(from: input, to: output)
            else { throw WaveError.notOurs }
            converter.primeMethod = .normal
            next.converter = converter
        }
        let target = Int(((chunk.time - origin) * Audio.rate).rounded())
        let gap = try pad(to: target)
        next.skip = max(0, file.frames - target)
        run = next
        return gap
    }

    private func pad(to target: Int) throws -> Gap? {
        let missing = target - file.frames
        guard missing > 0 else { return nil }
        let gap = Gap(start: Double(file.frames) / Audio.rate, length: Double(missing) / Audio.rate)
        var left = missing
        while left > 0 {
            let count = min(left, 65_536)
            try file.write([Float](repeating: 0, count: count))
            left -= count
        }
        guard gap.length > Self.tolerance else { return nil }
        gaps.append(gap)
        return gap
    }

    private func finishRun() throws {
        guard let current = run else { return }
        if current.converter != nil {
            let total = Int((Double(current.inputFrames) / current.rate * Audio.rate).rounded())
            let tail = try convert([], ending: true)
            try place(Array(tail.prefix(max(0, total - current.outputFrames))))
        }
        run = nil
    }

    private func place(_ samples: [Float]) throws {
        run!.outputFrames += samples.count
        guard let last = samples.last else { return }
        if run!.skip > 0 {
            let dropped = min(run!.skip, samples.count)
            run!.skip -= dropped
            try file.write(Array(samples.dropFirst(dropped)))
        } else if run!.skip < 0 {
            let added = -run!.skip
            run!.skip = 0
            try file.write(samples + [Float](repeating: last, count: added))
        } else {
            try file.write(samples)
        }
    }

    private func convert(_ samples: [Float], ending: Bool) throws -> [Float] {
        guard let converter = run?.converter else { return samples }
        var input: AVAudioPCMBuffer?
        if !samples.isEmpty {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: AVAudioFrameCount(samples.count)) else {
                throw WaveError.notOurs
            }
            buffer.frameLength = buffer.frameCapacity
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
            input = buffer
        }
        let feed = Feed(input, ending: ending)
        var result: [Float] = []
        while true {
            guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: 8_192) else { throw WaveError.notOurs }
            var failure: NSError?
            let status = converter.convert(to: output, error: &failure) { _, state in feed.next(state) }
            if let failure { throw failure }
            result += UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength))
            if status != .haveData || output.frameLength == 0 { return result }
        }
    }
}

private final class Feed: @unchecked Sendable {
    private var buffer: AVAudioPCMBuffer?
    private let ending: Bool

    init(_ buffer: AVAudioPCMBuffer?, ending: Bool) {
        self.buffer = buffer
        self.ending = ending
    }

    func next(_ state: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        guard let ready = buffer else {
            state.pointee = ending ? .endOfStream : .noDataNow
            return nil
        }
        buffer = nil
        state.pointee = .haveData
        return ready
    }
}
