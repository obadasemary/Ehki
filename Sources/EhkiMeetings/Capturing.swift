import Foundation

public enum Opening: Equatable, Sendable {
    case waiting
    case open(isAllowed: Bool)
    case unanswered
    case failed(String)
}

public protocol Capturing: Sendable {
    func opening() -> Opening
    func stop() async
}

public struct Sink: Sendable {
    public var sound: @Sendable (Track, Chunk) -> Void
    public var event: @Sendable (CaptureEvent) -> Void
    public var tick: @Sendable (_ isOtherAppPlaying: Bool) -> Void

    public init(
        sound: @escaping @Sendable (Track, Chunk) -> Void, event: @escaping @Sendable (CaptureEvent) -> Void = { _ in },
        tick: @escaping @Sendable (Bool) -> Void = { _ in }
    ) {
        self.sound = sound
        self.event = event
        self.tick = tick
    }
}

public protocol CaptureSource: Sendable {
    func now() -> Double
    func open(microphone: String?, _ sink: Sink) -> any Capturing
    func usesHeadphones() -> Bool?
    func playTestSound() async
}
