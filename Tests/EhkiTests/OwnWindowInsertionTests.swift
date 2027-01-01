import AppKit
@testable import Ehki
import EhkiCore
import Testing

@MainActor
struct OwnWindowInsertionTests {
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: true)

    private func inserter() -> TextInserter {
        window.isReleasedWhenClosed = false
        return TextInserter { [window] in window }
    }

    @Test func aTextBoxGetsTheParagraphs() async {
        let box = NSTextView(frame: window.contentView!.bounds)
        window.contentView!.addSubview(box)
        window.makeFirstResponder(box)
        let inserter = inserter()
        inserter.rememberTarget()
        #expect(await inserter.insert("one\ntwo") == .inserted)
        #expect(box.string == "one\ntwo")
        #expect(!inserter.lastPlace.isPrivate)
    }

    @Test func aTextFieldGetsOneLine() async {
        let field = NSTextField(frame: window.contentView!.bounds)
        window.contentView!.addSubview(field)
        window.makeFirstResponder(field)
        let inserter = inserter()
        inserter.rememberTarget()
        #expect(await inserter.insert("one\ntwo") == .inserted)
        #expect(field.currentEditor()?.string == "one two")
    }

    @Test func aPasswordFieldIsRefusedAndPrivate() async {
        let field = NSSecureTextField(frame: window.contentView!.bounds)
        window.contentView!.addSubview(field)
        window.makeFirstResponder(field)
        let inserter = inserter()
        inserter.rememberTarget()
        #expect(inserter.lastPlace.isPrivate)
        #expect(await inserter.insert("secret") == .refused)
        #expect(field.currentEditor()?.string == "")
        window.makeFirstResponder(nil)
    }
}
