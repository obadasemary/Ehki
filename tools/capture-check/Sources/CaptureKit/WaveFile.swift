import Foundation

public enum WaveError: Error {
    case cannotCreate
    case notOurs
}

public final class WaveWriter {
    private static let header = 44
    private let handle: FileHandle
    public private(set) var frames = 0

    public init(url: URL) throws {
        let made = FileManager.default.createFile(atPath: url.path, contents: Self.head(0), attributes: [.posixPermissions: 0o600])
        guard made else { throw WaveError.cannotCreate }
        handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
    }

    public func write(_ samples: [Float]) throws {
        guard !samples.isEmpty else { return }
        try handle.write(contentsOf: samples.withUnsafeBytes { Data($0) })
        frames += samples.count
    }

    public func sync() throws {
        try handle.seek(toOffset: 0)
        try handle.write(contentsOf: Self.head(frames))
        try handle.seekToEnd()
        try handle.synchronize()
    }

    public func close() throws {
        try sync()
        try handle.close()
    }

    private static func head(_ frames: Int) -> Data {
        var data = Data()
        func add(_ text: String) { data.append(contentsOf: text.utf8) }
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(frames * 4)
        add("RIFF"); add(bytes + 36); add("WAVEfmt "); add(UInt32(16)); add(UInt16(3)); add(UInt16(1))
        add(UInt32(Audio.rate)); add(UInt32(Audio.rate) * 4); add(UInt16(4)); add(UInt16(32)); add("data"); add(bytes)
        return data
    }
}

public final class WaveReader {
    private let handle: FileHandle
    public let frames: Int

    public init(url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        let size = Int(try handle.seekToEnd())
        try handle.seek(toOffset: 0)
        guard size >= 44, let head = try handle.read(upToCount: 44), head.prefix(4) == Data("RIFF".utf8),
              head[20] == 3, head[36..<40] == Data("data".utf8)
        else {
            throw WaveError.notOurs
        }
        frames = (size - 44) / 4
    }

    deinit { try? handle.close() }

    public func read(from start: Int, count: Int) throws -> [Float] {
        let low = min(max(0, start), frames)
        let high = min(max(low, start + count), frames)
        guard high > low else { return [] }
        try handle.seek(toOffset: UInt64(44 + low * 4))
        guard let data = try handle.read(upToCount: (high - low) * 4) else { return [] }
        return data.withUnsafeBytes { bytes in
            (0..<bytes.count / 4).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) }
        }
    }

    public func seconds(_ range: ClosedRange<Double>) throws -> [Float] {
        let low = Int(range.lowerBound * Audio.rate)
        return try read(from: low, count: Int(range.upperBound * Audio.rate) - low)
    }
}
