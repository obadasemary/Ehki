import EhkiCore
import Testing

struct InsertionPrivacyTests {
    private let slack = InsertionProcess(pid: 10, path: "/Applications/Slack.app/Contents/MacOS/Slack")
    private let bitwarden = InsertionProcess(pid: 20, path: "/Applications/Bitwarden.app/Contents/MacOS/Bitwarden")
    private let prompt = InsertionProcess(
        pid: 30, path: "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/MacOS/SecurityAgent"
    )
    private let text = InsertionField(role: "AXTextArea", subrole: nil, attributes: [])
    private let password = InsertionField(role: "AXTextField", subrole: "AXSecureTextField", attributes: [])

    @Test func anOrdinaryFieldIsNotPrivate() {
        #expect(!InsertionPrivacy(field: text, secureInput: .off, target: slack).isPrivate)
        #expect(!InsertionPrivacy(field: nil, secureInput: .off, target: slack).isPrivate)
        #expect(!InsertionPrivacy(field: nil, secureInput: .off, target: nil).isPrivate)
    }

    @Test func aPasswordFieldIsPrivate() {
        #expect(InsertionPrivacy(field: password, secureInput: .off, target: slack).refusal == .passwordField)
    }

    @Test func aPasswordPromptOverAnotherAppIsPrivate() {
        #expect(InsertionPrivacy(field: nil, secureInput: .on(owner: prompt), target: slack).refusal == .secureInput)
        #expect(InsertionPrivacy(field: nil, secureInput: .on(owner: bitwarden), target: bitwarden).refusal == .secureInput)
    }

    @Test func aBackgroundAppHoldingSecureInputDoesNotMakeAKnownTargetPrivate() {
        #expect(!InsertionPrivacy(field: nil, secureInput: .on(owner: bitwarden), target: slack).isPrivate)
    }

    @Test func anUnknownTargetIsPrivateWhileSecureInputIsOn() {
        #expect(InsertionPrivacy(field: nil, secureInput: .on(owner: bitwarden), target: slack, isTargetKnown: false).isPrivate)
        #expect(InsertionPrivacy(field: nil, secureInput: .on(owner: bitwarden), target: nil).isPrivate)
        #expect(!InsertionPrivacy(field: nil, secureInput: .off, target: slack, isTargetKnown: false).isPrivate)
    }

    @Test func whatIsRefusedAsPrivateIsAlwaysPrivateForHistory() {
        for field in [nil, text, password] {
            for input in [InsertionSecureInput.off, .on(owner: nil), .on(owner: slack), .on(owner: bitwarden), .on(owner: prompt)] {
                for isKnown in [true, false] {
                    let privacy = InsertionPrivacy(field: field, secureInput: input, target: slack, isTargetKnown: isKnown)
                    let refusal = InsertionCheck(
                        kind: .unrecognised, sameApp: true, sameWindow: true, sameField: true, remembered: field, current: field, privacy: privacy
                    ).refusal
                    #expect(privacy.isPrivate == (refusal == .passwordField || refusal == .secureInput))
                }
            }
        }
    }
}
