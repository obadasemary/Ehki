import Foundation

public enum Opening: Equatable, Sendable {
    case waiting
    case open(probe: Bool, answered: Double)
    case unanswered
    case failed(String)
}

public protocol Capturing: Sendable {
    func opening() -> Opening
    func stop() async
}

public struct Sink: Sendable {
    public var sound: @Sendable (Track, Chunk) -> Void
    public var event: @Sendable (Event) -> Void

    public init(sound: @escaping @Sendable (Track, Chunk) -> Void, event: @escaping @Sendable (Event) -> Void) {
        self.sound = sound
        self.event = event
    }
}

public protocol Backend: Sendable {
    func now() -> Double
    func askMicrophone() async -> Bool
    func open(_ sink: Sink) -> any Capturing
    func activity() -> Activity
    func route() -> Route?
    func playTestSound(_ url: URL) async
}
