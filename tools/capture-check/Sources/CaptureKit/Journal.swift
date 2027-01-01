import Foundation

public enum Mode: String, Codable, Sendable, CaseIterable {
    case quiet
    case long
    case call
}

public enum CallApp: String, Codable, Sendable, CaseIterable {
    case zoom
    case meet
    case other

    public var name: String {
        switch self {
        case .zoom: "Zoom"
        case .meet: "Meet"
        case .other: "برنامج تاني"
        }
    }

    public func matches(_ bundle: String) -> Bool {
        let browsers = ["com.google.Chrome", "com.apple.Safari", "com.apple.WebKit", "company.thebrowser", "com.microsoft.edgemac",
                        "com.brave.Browser", "org.mozilla.firefox", "org.chromium", "com.vivaldi", "com.operasoftware"]
        return switch self {
        case .zoom: bundle.hasPrefix("us.zoom")
        case .meet: browsers.contains { bundle.hasPrefix($0) }
        case .other: !bundle.isEmpty && !Activity.isSystem(bundle)
        }
    }
}

public struct Activity: Codable, Equatable, Sendable {
    public var holders: [String]
    public var playing: [String]

    public init(holders: [String] = [], playing: [String] = []) {
        self.holders = holders
        self.playing = playing
    }

    static func isSystem(_ bundle: String) -> Bool {
        bundle.hasPrefix("com.apple.") && !["com.apple.WebKit", "com.apple.Safari", "com.apple.avconferenced", "com.apple.FaceTime"]
            .contains { bundle.hasPrefix($0) }
    }
}

public struct Route: Codable, Equatable, Sendable {
    public var headphones: Bool
    public var kind: String

    public init(headphones: Bool, kind: String) {
        self.headphones = headphones
        self.kind = kind
    }
}

public struct Microphone: Codable, Equatable, Sendable {
    public var id: String
    public var kind: String

    public init(id: String, kind: String) {
        self.id = id
        self.kind = kind
    }
}

public struct Event: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case activity, route, microphone, format, interrupted, recovered, gap, sentence, cannotHear, hearsAgain, refused, dropped, ended
    }

    public var at: Double
    public var kind: Kind
    public var track: Track?
    public var activity: Activity?
    public var route: Route?
    public var microphone: Microphone?
    public var gap: Gap?
    public var sentence: Int?
    public var take: Int?
    public var note: String?
    public var rate: Double?
    public var levels: [Float]?

    public init(_ kind: Kind, at: Double = 0, track: Track? = nil, note: String? = nil) {
        self.at = at
        self.kind = kind
        self.track = track
        self.note = note
    }
}

public struct SessionInfo: Codable, Equatable, Sendable {
    public var mode: Mode
    public var app: CallApp?
    public var started: Date

    public init(mode: Mode, app: CallApp? = nil, started: Date = Date()) {
        self.mode = mode
        self.app = app
        self.started = started
    }
}

public final class Journal {
    private let handle: FileHandle
    private let encoder = JSONEncoder()

    public init(url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw WaveError.cannotCreate
        }
        handle = try FileHandle(forWritingTo: url)
    }

    public func add(_ event: Event) throws {
        var line = try encoder.encode(event)
        line.append(10)
        try handle.write(contentsOf: line)
    }

    public func sync() throws { try handle.synchronize() }
    public func close() throws { try handle.close() }

    public static func read(_ url: URL) throws -> [Event] {
        let decoder = JSONDecoder()
        return try Data(contentsOf: url).split(separator: 10).compactMap { try? decoder.decode(Event.self, from: $0) }
    }
}
