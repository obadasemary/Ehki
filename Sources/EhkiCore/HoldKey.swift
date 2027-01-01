import Foundation

public struct HoldKey: Sendable {
    public enum Style: String, CaseIterable, Sendable {
        case hold
        case press
    }

    public enum Event: Equatable, Sendable {
        case down
        case up
        case otherKey
        case escape
    }

    public enum Action: Equatable, Sendable {
        case begin
        case beginHandsFree
        case lock
        case finish
        case cancel
        case tap
    }

    private enum State: Equatable {
        case idle
        case holding(since: TimeInterval, secondTap: Bool)
        case pressing(since: TimeInterval)
        case handsFree
        case finishing
    }

    public static let shortestHold: TimeInterval = 0.3
    public static let doubleTapGap: TimeInterval = 0.35
    public static let longestPress: TimeInterval = 0.8

    public var style: Style

    private var state = State.idle
    private var lastTap: TimeInterval?

    public init(style: Style = .hold) { self.style = style }

    public var isActive: Bool {
        switch state {
        case .holding, .handsFree: true
        case .idle, .pressing, .finishing: false
        }
    }

    public mutating func handle(_ event: Event, at time: TimeInterval) -> Action? {
        switch (state, event) {
        case (.idle, .down) where style == .press:
            state = .pressing(since: time)
            return nil
        case let (.pressing(since), .up):
            state = time - since <= Self.longestPress ? .handsFree : .idle
            return state == .handsFree ? .beginHandsFree : nil
        case (.pressing, .otherKey), (.pressing, .escape):
            state = .idle
            return nil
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
            return .tap
        case (.handsFree, .down):
            state = .finishing
            return .finish
        case (.finishing, .up):
            state = .idle
            return nil
        case (.holding, .otherKey), (.holding, .escape), (.handsFree, .escape):
            reset()
            return .cancel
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
