import EhkiCore
import Testing

struct InsertionWriteTests {
    private let write = InsertionWrite(before: 10, selected: 4, written: 7)

    @Test func theExpectedCountConfirmsTheWrite() {
        #expect(write.result(count: 13, selected: 0) == .inserted)
    }

    @Test func anotherCountMeansSomethingWasWritten() {
        #expect(write.result(count: 12, selected: 0) == .pasted)
    }

    @Test func anUnchangedOrUnreadableCountIsNotAnAnswerYet() {
        #expect(write.result(count: 10, selected: 4) == nil)
        #expect(write.result(count: nil, selected: nil) == nil)
    }

    @Test func replacingWithTheSameLengthIsConfirmedByTheSelection() {
        let same = InsertionWrite(before: 10, selected: 4, written: 4)
        #expect(same.result(count: 10, selected: 4) == nil)
        #expect(same.result(count: 10, selected: nil) == nil)
        #expect(same.result(count: 10, selected: 0) == .inserted)
    }

    @Test(arguments: [Int32(0), -25200, -25202, -25204, -25211, -25213])
    func aWriteThatMayHaveLandedIsNeverFollowedByAPaste(code: Int32) {
        #expect(!InsertionWrite.mayPaste(afterError: code))
    }

    @Test(arguments: [Int32(-25201), -25205, -25206, -25208, -25212])
    func aWriteTheFieldDoesNotSupportMayBePasted(code: Int32) {
        #expect(InsertionWrite.mayPaste(afterError: code))
    }
}
