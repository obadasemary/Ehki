import CryptoKit
import EhkiEngines
@testable import EhkiMeetings
import Foundation

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Double
    init(_ value: Double = 1_000) { self.value = value }
    var now: Double { lock.withLock { value } }
    func move(to time: Double) { lock.withLock { value = time } }
}

final class TestFolder {
    let url = URL.temporaryDirectory.appending(path: "ehki-meetings-\(UUID().uuidString)")
    let key = SymmetricKey(size: .bits256)
    deinit { try? FileManager.default.removeItem(at: url) }

    func files(_ id: UUID = UUID()) -> MeetingFiles {
        MeetingFiles(folder: url.appending(path: id.uuidString), meeting: id, key: key)
    }
}

enum Made {
    static func tone(seconds: Double, rate: Double = 16_000, hertz: Double = 440, level: Float = 0.2, from start: Double = 0) -> [Float] {
        let first = Int((start * rate).rounded())
        return (0..<Int((seconds * rate).rounded())).map { Float(sin(2 * .pi * hertz * Double(first + $0) / rate)) * level }
    }
}

final class TestCall {
    static let chunk = 0.02
    let clock = TestClock()
    let recorder: MeetingRecorder
    let files: MeetingFiles
    private let began: Double
    private var feeds = 0

    init(_ files: MeetingFiles, freeSpace: @escaping @Sendable () -> Int64? = { nil }) throws {
        self.files = files
        began = clock.now
        recorder = try MeetingRecorder(files: files, now: { [clock] in clock.now }, freeSpace: freeSpace)
    }

    var time: Double { clock.now - began }

    func run(
        _ seconds: Double, me: Float? = 0.2, others: Float? = 0.2, rate: (me: Double, others: Double) = (48_000, 44_100), playing: Bool = true
    ) {
        for _ in 0..<Int((seconds / Self.chunk).rounded()) {
            let at = began + Double(feeds) * Self.chunk
            feeds += 1
            if let me {
                recorder.append(Chunk(samples: Made.tone(seconds: Self.chunk, rate: rate.me, level: me, from: at - began), rate: rate.me, time: at), to: .me)
            }
            if let others {
                let samples = Made.tone(seconds: Self.chunk, rate: rate.others, hertz: 660, level: others, from: at - began)
                recorder.append(Chunk(samples: samples, rate: rate.others, time: at), to: .others)
            }
            clock.move(to: at + Self.chunk)
            if feeds.isMultiple(of: 25) { recorder.tick(isOtherAppPlaying: playing) }
        }
        recorder.settle()
    }

    func skip(_ seconds: Double) {
        recorder.settle()
        feeds += Int((seconds / Self.chunk).rounded())
        clock.move(to: began + Double(feeds) * Self.chunk)
    }

    func level(_ track: Track, _ range: Range<Double>) throws -> Float {
        try Sound.rms(files.read(track).samples(in: Int(range.lowerBound * 16_000)..<Int(range.upperBound * 16_000)))
    }
}
