import AppKit
@testable import Ehki
import Testing

@MainActor
struct ClipboardLoanTests {
    private let board = NSPasteboard.withUniqueName()

    private func text() -> String? { board.string(forType: .string) }

    private func copy(_ text: String) {
        board.clearContents()
        board.setString(text, forType: .string)
    }

    @Test func theOldClipboardComesBack() async {
        copy("mine")
        let loan = ClipboardLoan(board: board)
        loan.lend("dictated", for: .milliseconds(60))
        #expect(text() == "dictated")
        await loan.waitUntilReturned()
        #expect(text() == "mine")
    }

    @Test func aSecondPasteBeforeThatStillBringsBackTheOldOne() async {
        copy("mine")
        let loan = ClipboardLoan(board: board)
        loan.lend("one", for: .milliseconds(60))
        loan.lend("two", for: .milliseconds(60))
        #expect(text() == "two")
        await loan.waitUntilReturned()
        #expect(text() == "mine")
    }

    @Test func somethingCopiedMeanwhileIsKept() async {
        copy("mine")
        let loan = ClipboardLoan(board: board)
        loan.lend("dictated", for: .milliseconds(60))
        copy("newer")
        await loan.waitUntilReturned()
        #expect(text() == "newer")
        loan.lend("again", for: .milliseconds(20))
        await loan.waitUntilReturned()
        #expect(text() == "newer")
    }
}
