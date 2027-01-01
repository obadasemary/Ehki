import EhkiCore
import Testing

struct InsertionFocusTests {
    private let spotlight = InsertionProcess(pid: 20, path: "/System/Library/CoreServices/Spotlight.app/Contents/MacOS/Spotlight")
    private let helper = InsertionProcess(
        pid: 30, path: "/Applications/Claude.app/Contents/Frameworks/Claude Helper (Renderer).app/Contents/MacOS/Claude Helper (Renderer)"
    )
    private let webKit = InsertionProcess(
        pid: 40, path: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent"
    )

    @Test func theAppWithTheKeyboardWinsOverTheFrontmostOne() {
        #expect(InsertionFocus.app(focused: 20, elementOwner: nil, frontmost: 10) == 20)
    }

    @Test func aPanelAppIsFoundThroughItsFieldWhenTheSystemStillNamesTheFrontmostApp() {
        #expect(InsertionFocus.app(focused: 10, elementOwner: spotlight, frontmost: 10) == 20)
    }

    @Test func helperProcessesAreNeverTheTarget() {
        #expect(InsertionFocus.app(focused: 10, elementOwner: helper, frontmost: 10) == 10)
        #expect(InsertionFocus.app(focused: 10, elementOwner: webKit, frontmost: 10) == 10)
        #expect(InsertionFocus.app(focused: nil, elementOwner: helper, frontmost: 10) == 10)
        #expect(InsertionFocus.app(focused: 10, elementOwner: InsertionProcess(pid: 50, path: nil), frontmost: 10) == 10)
    }

    @Test func aFailedQueryFallsBackToTheFrontmostApp() {
        #expect(InsertionFocus.app(focused: nil, elementOwner: nil, frontmost: 10) == 10)
        #expect(InsertionFocus.app(focused: nil, elementOwner: nil, frontmost: nil) == nil)
    }

    @Test func aTargetIsKnownOnlyWhenTheSystemNamesIt() {
        #expect(InsertionFocus.isKnown(focused: 10, elementOwner: nil))
        #expect(InsertionFocus.isKnown(focused: nil, elementOwner: spotlight))
        #expect(!InsertionFocus.isKnown(focused: nil, elementOwner: helper))
        #expect(!InsertionFocus.isKnown(focused: nil, elementOwner: nil))
    }
}
