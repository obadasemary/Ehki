import AppKit
import Carbon
@testable import Ehki
import Testing

@MainActor
struct LaunchTests {
    @MainActor private final class Other {
        var asked = 0
        var isGone = false
        var broughtForward = 0
        let quits: Bool

        init(quits: Bool) { self.quits = quits }

        var copy: Launch.Copy {
            Launch.Copy(
                quit: { [self] in
                    asked += 1
                    guard quits else { return }
                    Task {
                        try? await Task.sleep(for: .milliseconds(80))
                        isGone = true
                    }
                },
                isGone: { [self] in isGone }, bringForward: { [self] in broughtForward += 1 }
            )
        }
    }

    private func opened(_ reason: OSType?) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: kCoreEventClass, eventID: kAEOpenApplication, targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        if let reason { event.setParam(NSAppleEventDescriptor(enumCode: reason), forKeyword: keyAEPropData) }
        return event
    }

    @Test func onlyALoginStartIsQuiet() {
        #expect(Launch.isByLogin(opened(keyAELaunchedAsLogInItem)))
        #expect(!Launch.isByLogin(opened(nil)))
        #expect(!Launch.isByLogin(opened(keyAELaunchedAsServiceItem)))
        #expect(!Launch.isByLogin(nil))
    }

    @Test func theNewCopyWaitsUntilTheOldOneIsGone() async {
        let old = Other(quits: true)
        #expect(await Launch.takeOver(from: [old.copy]))
        #expect(old.isGone)
        #expect(old.asked == 1)
        #expect(old.broughtForward == 0)
    }

    @Test func aCopyThatStaysKeepsItsPlace() async {
        let old = Other(quits: false)
        #expect(await !Launch.takeOver(from: [old.copy], within: .milliseconds(120)))
        #expect(old.broughtForward == 1)
    }

    @Test func aloneItStartsAtOnce() async {
        #expect(await Launch.takeOver(from: [], within: .zero))
    }
}
