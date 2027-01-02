import Foundation

public struct MeetingCopy: Codable, Equatable, Sendable {
    public let id: UUID
    private let title: String
    private let started: Date
    private let length: Double
    private let wasInterrupted: Bool
    private let lines: [Meeting.Line]
    private let marks: [Meeting.Mark]
    private let readyAt: Date?
    private let notes: MeetingNotes?

    public init?(_ meeting: Meeting) {
        guard meeting.stage == .ready else { return nil }
        id = meeting.id
        title = meeting.title
        started = meeting.started
        length = meeting.length
        wasInterrupted = meeting.wasInterrupted
        lines = meeting.lines
        marks = meeting.marks
        readyAt = meeting.readyAt
        notes = meeting.notes
    }

    public init?(_ data: Data) {
        guard let copy = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = copy
    }

    public var data: Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try? encoder.encode(self)
    }

    public func meeting(over mine: Meeting?, hasAudio: Bool = false) -> Meeting {
        var meeting = mine ?? Meeting(id: id, title: title, started: started)
        if mine == nil {
            meeting.isAudioKept = hasAudio
            meeting.isSoundElsewhere = hasAudio ? nil : true
        }
        meeting.title = title
        meeting.started = started
        meeting.length = length
        meeting.stage = .ready
        meeting.wasInterrupted = wasInterrupted
        meeting.lines = lines
        meeting.marks = marks
        meeting.readyAt = readyAt
        meeting.notes = notes
        return meeting
    }
}
