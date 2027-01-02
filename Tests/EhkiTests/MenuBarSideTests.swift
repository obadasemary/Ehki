import AppKit
@testable import Ehki
import Testing

@MainActor
struct MenuBarSideTests {
    @Test func theMenuBarFollowsTheMacNotEhki() {
        #expect(MenuBarSide.direction(systemLanguages: ["en-US", "ar-US"]) == .leftToRight)
        #expect(MenuBarSide.direction(systemLanguages: ["ar-EG", "en-US"]) == .rightToLeft)
        #expect(MenuBarSide.direction(systemLanguages: []) == .leftToRight)
    }

    @Test func aFlippedMenuIsTurnedBack() {
        let menu = NSMenu()
        menu.userInterfaceLayoutDirection = MenuBarSide.system == .leftToRight ? .rightToLeft : .leftToRight
        MenuBarSide.turn(menu)
        #expect(menu.userInterfaceLayoutDirection == MenuBarSide.system)
    }

    @Test func anArabicEhkiTellsTheSystemWhichSideTheMacUses() {
        let onEnglish = MenuBarSide.launchDefaults(systemLanguages: ["en-US", "ar-US"])
        #expect(onEnglish == ["AppleTextDirection": true, "NSForceRightToLeftWritingDirection": true, "NSUseRTLForSystemUI": false])
        #expect(MenuBarSide.launchDefaults(systemLanguages: ["ar-EG"])["NSUseRTLForSystemUI"] == true)
    }

    @Test func theWindowButtonsFollowEhki() {
        #expect(EhkiWindow().windowTitlebarLayoutDirection == NSApplication.shared.userInterfaceLayoutDirection)
    }
}
