import EhkiEngines
import Foundation

final class SoundWriter {
    static let block = Int(Sound.rate)
    static let held = Int(Sound.rate / 2)

    private let handle: FileHandle
    private let records: SealedRecords
    private var pending: [Float] = []
    private var blocks = 0
    private var quiet: [Range<Int>] = []
    private(set) var frames = 0

    init(url: URL, records: SealedRecords) throws {
        handle = try SealedRecords.create(url)
        self.records = records
    }

    func write(_ samples: [Float]) throws {
        pending += samples
        frames += samples.count
        while pending.count >= Self.block + Self.held {
            try seal(Self.block)
        }
    }

    func silence(from start: Double, to end: Double?) {
        let first = max(0, Int(start * Sound.rate))
        let last = end.map { max(first, Int($0 * Sound.rate)) } ?? .max
        if let open = quiet.last, open.upperBound == .max { quiet.removeLast() }
        quiet.append(first..<last)
    }

    func sync() throws { try handle.synchronize() }

    func close() throws {
        while !pending.isEmpty { try seal(min(pending.count, Self.block)) }
        try handle.synchronize()
        try handle.close()
    }

    private func seal(_ count: Int) throws {
        let start = blocks * Self.block
        var samples = Array(pending.prefix(count))
        for range in quiet {
            for index in range.clamped(to: start..<start + count) { samples[index - start] = 0 }
        }
        quiet.removeAll { $0.upperBound <= start }
        let data = samples.map { Float16($0.isFinite ? max(-1, min(1, $0)) : 0) }.withUnsafeBytes { Data($0) }
        try handle.write(contentsOf: records.seal(data, at: blocks))
        blocks += 1
        pending.removeFirst(count)
    }
}

public struct MeetingSound: AudioSource {
    private static let record = SealedRecords.prefix + SealedRecords.overhead + SoundWriter.block * 2

    let url: URL
    let records: SealedRecords

    public var sampleCount: Int {
        get throws {
            let size = try Self.size(of: url)
            let whole = size / Self.record
            let rest = size - whole * Self.record
            guard rest > SealedRecords.prefix + SealedRecords.overhead else { return whole * SoundWriter.block }
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            try handle.seek(toOffset: UInt64(whole * Self.record))
            guard let length = try SealedRecords.length(handle.read(upToCount: SealedRecords.prefix) ?? Data()), length == rest - SealedRecords.prefix else {
                return whole * SoundWriter.block
            }
            return whole * SoundWriter.block + (length - SealedRecords.overhead) / 2
        }
    }

    public func samples(in range: Range<Int>) throws -> [Float] {
        let range = try range.clamped(to: 0..<sampleCount)
        guard !range.isEmpty else { return [] }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var found: [Float] = []
        found.reserveCapacity(range.count)
        for index in range.lowerBound / SoundWriter.block...(range.upperBound - 1) / SoundWriter.block {
            let start = index * SoundWriter.block
            let wanted = range.clamped(to: start..<start + SoundWriter.block)
            try handle.seek(toOffset: UInt64(index * Self.record))
            guard let length = try SealedRecords.length(handle.read(upToCount: SealedRecords.prefix) ?? Data()), length <= Self.record,
                  let sealed = try handle.read(upToCount: length), let data = records.open(sealed, at: index)
            else {
                found += [Float](repeating: 0, count: wanted.count)
                continue
            }
            data.withUnsafeBytes { bytes in
                for sample in wanted { found.append(Float(bytes.loadUnaligned(fromByteOffset: (sample - start) * 2, as: Float16.self))) }
            }
        }
        return found
    }

    private static func size(of url: URL) throws -> Int {
        try (FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
    }
}
