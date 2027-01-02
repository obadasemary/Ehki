import Foundation

public struct Meeting: Codable, Equatable, Identifiable, Sendable {
    public enum Stage: String, Codable, Sendable {
        case recording
        case writing
        case ready
        case stuck
    }

    public struct Line: Codable, Equatable, Identifiable, Sendable {
        public var id: Int
        public var track: Track
        public var start: Double
        public var end: Double
        public var text: String
        public var isUnsure: Bool

        public init(id: Int, track: Track, start: Double, end: Double, text: String, isUnsure: Bool = false) {
            self.id = id
            self.track = track
            self.start = start
            self.end = end
            self.text = text
            self.isUnsure = isUnsure
        }
    }

    public struct Mark: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case notWritten
            case lost
            case cannotHear
            case dictation
            case pause
        }

        public var kind: Kind
        public var track: Track?
        public var start: Double
        public var end: Double

        public init(_ kind: Kind, track: Track? = nil, start: Double, end: Double) {
            self.kind = kind
            self.track = track
            self.start = start
            self.end = end
        }
    }

    public struct Progress: Codable, Equatable, Sendable {
        public var written: [String: Double] = [:]
        public var finished: Set<String> = []
        public var attempts = 0

        public init() {}
    }

    public let id: UUID
    public var title: String
    public var started: Date
    public var length: Double
    public var stage: Stage
    public var usedHeadphones: Bool?
    public var wasInterrupted = false
    public var stoppedBecause: String?
    public var lines: [Line] = []
    public var marks: [Mark] = []
    public var progress = Progress()
    public var readyAt: Date?
    public var isAudioKept = true
    public var isSoundElsewhere: Bool?
    public var notesAccount: String?
    public var notes: MeetingNotes?

    public init(id: UUID = UUID(), title: String, started: Date, length: Double = 0, stage: Stage = .recording) {
        self.id = id
        self.title = title
        self.started = started
        self.length = length
        self.stage = stage
    }

    public var hasWords: Bool { lines.contains { !$0.text.isEmpty } }
}

public struct MeetingNotes: Codable, Equatable, Sendable {
    public struct Point: Codable, Equatable, Identifiable, Sendable {
        public enum Kind: String, Codable, CaseIterable, Sendable {
            case decision
            case discussed
            case task
            case question
            case topic
        }

        public var id: Int
        public var kind: Kind
        public var line: Int
        public var words: String
        public var text: String
        public var agreed: Int?
        public var owner: String?
        public var isOwnerAccepted = false
        public var date: String?

        public init(
            id: Int, kind: Kind, line: Int, words: String, text: String, agreed: Int? = nil, owner: String? = nil, date: String? = nil
        ) {
            self.id = id
            self.kind = kind
            self.line = line
            self.words = words
            self.text = text
            self.agreed = agreed
            self.owner = owner
            self.date = date
        }
    }

    public struct Sentence: Codable, Equatable, Sendable {
        public var text: String
        public var points: [Int]

        public init(text: String, points: [Int]) {
            self.text = text
            self.points = points
        }
    }

    public struct Span: Codable, Equatable, Sendable {
        public var start: Double
        public var end: Double

        public init(start: Double, end: Double) {
            self.start = start
            self.end = end
        }
    }

    public var summary: [Sentence]
    public var points: [Point]
    public var unread: [Span]
    public var dropped: Int
    public var writer: String
    public var written: Date

    public init(summary: [Sentence], points: [Point], unread: [Span] = [], dropped: Int = 0, writer: String, written: Date) {
        self.summary = summary
        self.points = points
        self.unread = unread
        self.dropped = dropped
        self.writer = writer
        self.written = written
    }

    public func points(_ kind: Point.Kind) -> [Point] { points.filter { $0.kind == kind } }
}
