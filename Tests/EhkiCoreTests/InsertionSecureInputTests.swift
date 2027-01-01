import EhkiCore
import Testing

struct InsertionSecureInputTests {
    private let slack = InsertionProcess(pid: 10, path: "/Applications/Slack.app/Contents/MacOS/Slack")
    private let bitwarden = InsertionProcess(pid: 20, path: "/Applications/Bitwarden.app/Contents/MacOS/Bitwarden")

    @Test func offNeverBlocks() {
        #expect(!InsertionSecureInput.off.blocks(slack))
    }

    @Test func theTargetItselfBlocks() {
        #expect(InsertionSecureInput.on(owner: slack).blocks(slack))
    }

    @Test func aHelperOfTheTargetBlocks() {
        let helper = InsertionProcess(pid: 11, path: "/Applications/Slack.app/Contents/Frameworks/Slack Helper.app/Contents/MacOS/Slack Helper")
        #expect(InsertionSecureInput.on(owner: helper).blocks(slack))
        #expect(InsertionSecureInput.on(owner: slack).blocks(helper))
    }

    @Test func anotherAppDoesNotBlock() {
        #expect(!InsertionSecureInput.on(owner: bitwarden).blocks(slack))
    }

    @Test func anUnknownOwnerBlocks() {
        #expect(InsertionSecureInput.on(owner: nil).blocks(slack))
        #expect(InsertionSecureInput.on(owner: InsertionProcess(pid: 30, path: nil)).blocks(slack))
        #expect(InsertionSecureInput.on(owner: bitwarden).blocks(InsertionProcess(pid: 10, path: nil)))
    }

    @Test func aSharedSystemServiceBlocksBecauseItMayServeTheTarget() {
        let service = InsertionProcess(pid: 31, path: "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/x")
        #expect(InsertionSecureInput.on(owner: service).blocks(slack))
    }

    @Test func loginwindowIsNotARealOwner() {
        let loginwindow = InsertionProcess(pid: 396, path: "/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow")
        #expect(InsertionSecureInput.on(owner: loginwindow).blocks(slack))
    }
}
