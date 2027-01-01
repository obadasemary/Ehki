import Foundation

public struct AccessibilityGuide: Equatable, Sendable {
    public enum Help: Equatable, Sendable {
        case notInList
        case alreadyOn
    }

    public enum State: Equatable, Sendable {
        case notAllowed
        case waiting(Help?)
        case starting
        case keysFailed
        case allowed
    }

    public static let patience: TimeInterval = 30
    public static let triesForKeys = 3

    public private(set) var state = State.notAllowed
    private var couldType: Bool?
    private var waitsSince: TimeInterval = 0
    private var failedTries = 0

    public init() {}

    public var isWaiting: Bool {
        if case .waiting = state { true } else { false }
    }

    public mutating func wait(at time: TimeInterval) {
        guard couldType != true else { return }
        state = .waiting(nil)
        waitsSince = time
    }

    public mutating func stopWaiting() {
        if isWaiting { state = .notAllowed }
    }

    public mutating func show(_ help: Help) {
        if isWaiting { state = .waiting(help) }
    }

    public mutating func check(canType: Bool, areKeysRunning: Bool, at time: TimeInterval) -> Bool {
        defer { couldType = canType }
        guard canType else {
            failedTries = 0
            if !isWaiting {
                state = .notAllowed
            } else if state == .waiting(nil), time - waitsSince >= Self.patience {
                state = .waiting(.alreadyOn)
            }
            return false
        }
        failedTries = areKeysRunning ? 0 : failedTries + 1
        state = areKeysRunning ? .allowed : failedTries < Self.triesForKeys ? .starting : .keysFailed
        return couldType == false
    }
}
