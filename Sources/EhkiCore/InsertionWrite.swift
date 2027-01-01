import Foundation

public struct InsertionWrite: Equatable, Sendable {
    private let before: Int
    private let expected: Int

    public init(before: Int, selected: Int, written: Int) {
        self.before = before
        expected = before - selected + written
    }

    public func result(count: Int?, selected: Int?) -> InsertionResult? {
        guard let count else { return nil }
        if expected == before, count == before { return selected == 0 ? .inserted : nil }
        if count == expected { return .inserted }
        return count == before ? nil : .pasted
    }

    public static func mayPaste(afterError code: Int32) -> Bool {
        [-25201, -25205, -25206, -25208, -25212].contains(code)
    }
}
