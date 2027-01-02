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

    @Test func aDownloadedUpdateOffersARestart() {
        var installs = 0
        #expect(updates.reminder.takeOver("0.2.0", isCritical: false) { installs += 1 })
        #expect(updates.ready == "0.2.0")
        updates.restart()
        updates.restart()
        #expect(installs == 2)
    }

    @Test func sparkleShowsACriticalUpdateItself() {
        #expect(!updates.reminder.takeOver("0.2.0", isCritical: true) {})
        #expect(updates.ready == nil)
    }

    @Test func theLicencesOpenOnGitHub() throws {
        #expect(About.licenses.host() == "github.com")
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        #expect(FileManager.default.fileExists(atPath: root.appending(path: About.licenses.lastPathComponent).path))
    }

    @Test func theReminderGoesOnceTheUpdateIsSeen() {
        updates.reminder.show("0.2.0", askedByUser: false)
        updates.reminder.standardUserDriverWillFinishUpdateSession()
        #expect(updates.waiting == nil)
    }
}
