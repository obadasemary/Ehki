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
}
