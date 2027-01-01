import EhkiCore
import Testing

struct InsertionTextTests {
    private let area = InsertionField(role: "AXTextArea", subrole: nil, attributes: [])
    private let line = InsertionField(role: "AXTextField", subrole: nil, attributes: [])
    private let xterm = InsertionField(role: "AXTextArea", subrole: nil, attributes: [], domClasses: ["xterm-helper-textarea"])

    @Test(arguments: ["a\nb", "a\r\nb", "a \n\n b", "a\u{2028}b", "a\u{2029}b", "\na\rb\n"])
    func aTerminalNeverGetsALineBreak(text: String) {
        #expect(InsertionText.fitted(text, kind: .terminal, field: nil) == "a b")
        #expect(InsertionText.fitted(text, kind: .terminal, field: area) == "a b")
        #expect(InsertionText.fitted(text, kind: .browserBased, field: xterm) == "a b")
    }

    @Test(arguments: [InsertionAppKind.browser, .browserBased, .unrecognised])
    func aSingleLineFieldGetsOneLine(kind: InsertionAppKind) {
        #expect(InsertionText.fitted("واحد\nاتنين", kind: kind, field: line) == "واحد اتنين")
    }

    @Test(arguments: [InsertionAppKind.browser, .browserBased, .unrecognised])
    func paragraphsAreKeptElsewhere(kind: InsertionAppKind) {
        #expect(InsertionText.fitted("a\n\nb", kind: kind, field: area) == "a\n\nb")
        #expect(InsertionText.fitted("a\nb", kind: kind, field: nil) == "a\nb")
    }

    @Test func textWithoutLineBreaksIsUntouched() {
        #expect(InsertionText.fitted("a  b", kind: .terminal, field: nil) == "a  b")
    }

    @Test func onlyAKnownNativeFieldGetsTheClipboardBackQuickly() {
        let web = InsertionField(role: "AXTextArea", subrole: nil, attributes: ["AXDOMClassList"])
        #expect(InsertionText.clipboardWait(kind: .unrecognised, field: area) == .milliseconds(700))
        #expect(InsertionText.clipboardWait(kind: .unrecognised, field: web) >= .seconds(2))
        #expect(InsertionText.clipboardWait(kind: .unrecognised, field: nil) >= .seconds(2))
        #expect(InsertionText.clipboardWait(kind: .browserBased, field: area) >= .seconds(2))
        #expect(InsertionText.clipboardWait(kind: .browser, field: area) >= .seconds(2))
    }
}
