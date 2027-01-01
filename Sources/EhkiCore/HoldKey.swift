import Foundation

public struct HoldKey: Sendable {
    public enum Style: String, CaseIterable, Codable, Sendable {
        case hold
        case press
        case doublePress
    }

    public enum Event: Equatable, Sendable {
        case down
        case up
        case otherKey
        case click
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
        case pressing(since: TimeInterval, starts: Bool)
        case handsFree(since: TimeInterval?)
        case finishing
    }

    public static let shortestHold: TimeInterval = 0.3
    public static let doubleTapGap: TimeInterval = 0.5
    public static let longestPress: TimeInterval = 0.8
    public static let extraTapGap: TimeInterval = 0.4

    public var style: Style

    private var state = State.idle
    private var lastTap: TimeInterval?
    private var lastStop: TimeInterval?

    public init(style: Style = .hold) { self.style = style }

    public var isActive: Bool {
        switch state {
        case .holding, .handsFree: true
        case .idle, .pressing, .finishing: false
        }
    }

    public mutating func handle(_ event: Event, at time: TimeInterval) -> Action? {
        if event == .down, isExtraTap(at: time) { return nil }
        switch (state, event) {
        case (.idle, .down) where style != .hold:
            state = .pressing(since: time, starts: style == .press || isSecondTap(at: time))
            lastTap = nil
            return nil
        case let (.pressing(since, starts), .up):
            guard starts, time - since <= Self.longestPress else {
                state = .idle
                lastTap = time - since <= Self.longestPress ? time : nil
                return nil
            }
            state = .handsFree(since: time)
            return .beginHandsFree
        case (.pressing, .otherKey), (.pressing, .click), (.pressing, .escape):
            state = .idle
            return nil
        case (.idle, .down):
            state = .holding(since: time, secondTap: isSecondTap(at: time))
            lastTap = nil
            return .begin
        case let (.holding(since, secondTap), .up):
            if secondTap, time - since <= Self.longestPress {
                state = .handsFree(since: time)
                return .lock
            }
            if time - since >= Self.shortestHold {
                state = .idle
                return .finish
            }
            state = .idle
            lastTap = time
            return .tap
        case (.handsFree, .down):
            state = .finishing
            lastStop = time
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
        state = .handsFree(since: nil)
    }

    public mutating func forgetTap() { lastTap = nil }

    private func isSecondTap(at time: TimeInterval) -> Bool {
        lastTap.map { time - $0 <= Self.doubleTapGap } ?? false
    }

    private func isExtraTap(at time: TimeInterval) -> Bool {
        let last: TimeInterval? = switch state {
        case let .handsFree(since): since
        case .idle: lastStop
        default: nil
        }
        return last.map { time - $0 <= Self.extraTapGap } ?? false
    }

    public mutating func reset() {
        lastTap = nil
        state = .idle
    }
}
