@testable import Ehki
import Foundation
import Sparkle
import Testing

@MainActor
struct UpdatesTests {
    private let updates = Updates()

    @Test func sparkleKnowsEhkiRemindsGently() {
        #expect(updates.reminder.supportsGentleScheduledUpdateReminders)
    }

    @Test func anUpdateFoundByItselfWaitsInTheMenu() {
        updates.reminder.show("0.2.0", askedByUser: false)
        #expect(updates.waiting == "0.2.0")
    }

    @Test func anUpdateTheUserAskedForIsNotAnnouncedAgain() {
        updates.reminder.show("0.2.0", askedByUser: true)
        #expect(updates.waiting == nil)
    }

    @Test func theReminderGoesOnceTheUpdateIsSeen() {
        updates.reminder.show("0.2.0", askedByUser: false)
        updates.reminder.standardUserDriverWillFinishUpdateSession()
        #expect(updates.waiting == nil)
    }
}
