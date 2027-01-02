import Foundation

public struct CaptureEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case microphone, interrupted, recovered, gap, cannotHear, hearsAgain, refused, dropped, dictation, dictated, paused, resumed, ended
    }

    public var at: Double
    public var kind: Kind
    public var track: Track?
    public var length: Double?
    public var note: String?

    public init(_ kind: Kind, at: Double = 0, track: Track? = nil, length: Double? = nil, note: String? = nil) {
        self.at = at
        self.kind = kind
        self.track = track
        self.length = length
        self.note = note
    }
}

final class CaptureLog {
    private let handle: FileHandle
    private let records: SealedRecords
    private var count = 0

    init(url: URL, records: SealedRecords) throws {
        handle = try SealedRecords.create(url)
        self.records = records
    }

    func add(_ event: CaptureEvent) throws {
        try handle.write(contentsOf: records.seal(JSONEncoder().encode(event), at: count))
        count += 1
    }

    func sync() throws { try handle.synchronize() }
    func close() throws { try handle.close() }

    static func read(_ url: URL, records: SealedRecords) -> [CaptureEvent] {
        guard var data = try? Data(contentsOf: url) else { return [] }
        var found: [CaptureEvent] = []
        var index = 0
        while let length = SealedRecords.length(data), data.count >= SealedRecords.prefix + length {
            let sealed = Data(data.dropFirst(SealedRecords.prefix).prefix(length))
            if let plain = records.open(sealed, at: index), let event = try? JSONDecoder().decode(CaptureEvent.self, from: plain) { found.append(event) }
            data = Data(data.dropFirst(SealedRecords.prefix + length))
            index += 1
        }
        return found
    }
}
