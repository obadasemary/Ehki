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
        case handsFree(since: TimeInterval?)
        case finishing
    }

    public static let shortestHold: TimeInterval = 0.3
    public static let doubleTapGap: TimeInterval = 0.35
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
        case (.idle, .down) where style == .press:
            state = .pressing(since: time)
            return nil
        case let (.pressing(since), .up):
            guard time - since <= Self.longestPress else {
                state = .idle
                return nil
            }
            state = .handsFree(since: time)
            return .beginHandsFree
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
                state = .handsFree(since: time)
                return .lock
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
