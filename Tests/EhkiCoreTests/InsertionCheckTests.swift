import EhkiCore
import Testing

struct InsertionCheckTests {
    private let native = InsertionField(role: "AXTextArea", subrole: nil, attributes: ["AXValue"])
    private let web = InsertionField(role: "AXTextArea", subrole: nil, attributes: ["AXValue", "AXDOMClassList"])

    private func refusal(
        kind: InsertionAppKind = .unrecognised, sameApp: Bool = true, sameWindow: Bool? = true, sameField: Bool = true,
        remembered: InsertionField?, current: InsertionField?, secureInputBlocks: Bool = false
    ) -> InsertionRefusal? {
        InsertionCheck(
            kind: kind, sameApp: sameApp, sameWindow: sameWindow, sameField: sameField,
            remembered: remembered, current: current, secureInputBlocks: secureInputBlocks
        ).refusal
    }

    @Test func nothingChanged() {
        #expect(refusal(remembered: native, current: native) == nil)
    }

    @Test func anotherAppIsRefused() {
        #expect(refusal(sameApp: false, remembered: native, current: native) == .otherApp)
    }

    @Test func anotherWindowIsRefusedButAnUnknownOneIsNot() {
        #expect(refusal(sameWindow: false, remembered: web, current: web) == .otherWindow)
        #expect(refusal(sameWindow: nil, remembered: web, current: web) == nil)
    }

    @Test func anotherNativeFieldIsRefused() {
        #expect(refusal(sameField: false, remembered: native, current: native) == .otherField)
        #expect(refusal(sameField: false, remembered: native, current: nil) == .otherField)
    }

    @Test func webContentMayReplaceItsElementInAnUnrecognisedApp() {
        #expect(refusal(sameField: false, remembered: web, current: web) == nil)
        let area = InsertionField(role: "AXWebArea", subrole: nil, attributes: [])
        #expect(refusal(sameField: false, remembered: area, current: web) == nil)
        #expect(refusal(sameField: false, remembered: nil, current: web) == nil)
    }

    @Test(arguments: [InsertionAppKind.browserBased, .pasteOnly])
    func recognisedAppsDoNotCompareFields(kind: InsertionAppKind) {
        #expect(refusal(kind: kind, sameField: false, remembered: native, current: native) == nil)
    }

    @Test(arguments: [InsertionAppKind.browserBased, .pasteOnly, .unrecognised])
    func passwordFieldsAreRefusedEverywhere(kind: InsertionAppKind) {
        let password = InsertionField(role: "AXTextField", subrole: "AXSecureTextField", attributes: ["AXDOMClassList"])
        #expect(refusal(kind: kind, remembered: password, current: password) == .passwordField)
    }

    @Test func secureInputIsRefused() {
        #expect(refusal(remembered: nil, current: nil, secureInputBlocks: true) == .secureInput)
    }

    @Test func onlyNativeTextFieldsAreWrittenDirectly() {
        #expect(native.isNativeText(in: .unrecognised))
        #expect(!native.isNativeText(in: .browserBased))
        #expect(!native.isNativeText(in: .pasteOnly))
        #expect(!web.isNativeText(in: .unrecognised))
        #expect(!InsertionField(role: "AXButton", subrole: nil, attributes: []).isNativeText(in: .unrecognised))
    }
}
