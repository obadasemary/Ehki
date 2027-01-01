import Foundation

public struct HoldKey: Sendable {
    public enum Event: Equatable, Sendable {
        case down
        case up
        case otherKey
        case escape
        case limitReached
    }

    public enum Action: Equatable, Sendable {
        case begin
        case lock
        case finish
        case cancel
    }

    private enum State: Equatable {
        case idle
        case holding(since: TimeInterval, secondTap: Bool)
        case handsFree
        case finishing
    }

    public static let shortestHold: TimeInterval = 0.3
    public static let doubleTapGap: TimeInterval = 0.35

    private var state = State.idle
    private var lastTap: TimeInterval?

    public init() {}

    public var isActive: Bool {
        switch state {
        case .holding, .handsFree: true
        case .idle, .finishing: false
        }
    }

    public mutating func handle(_ event: Event, at time: TimeInterval) -> Action? {
        switch (state, event) {
        case (.idle, .down):
            let secondTap = lastTap.map { time - $0 <= Self.doubleTapGap } ?? false
            lastTap = nil
            state = .holding(since: time, secondTap: secondTap)
            return .begin
        case let (.holding(since, secondTap), .up):
            if time - since >= Self.shortestHold {
                state = .idle
                return .finish
            }
            if secondTap {
                state = .handsFree
                return .lock
            }
            state = .idle
            lastTap = time
            return .cancel
        case (.handsFree, .down):
            state = .finishing
            return .finish
        case (.finishing, .up):
            state = .idle
            return nil
        case (.holding, .otherKey), (.holding, .escape), (.handsFree, .escape):
            reset()
            return .cancel
        case (.holding, .limitReached), (.handsFree, .limitReached):
            reset()
            return .finish
        default:
            return nil
        }
    }

    public mutating func startHandsFree() {
        lastTap = nil
        state = .handsFree
    }

    public mutating func reset() {
        lastTap = nil
        state = .idle
    }
}
