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
            remembered: remembered, current: current,
            privacy: InsertionPrivacy(
                field: current, secureInput: secureInputBlocks ? .on(owner: nil) : .off, target: InsertionProcess(pid: 1, path: nil)
            )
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

    @Test(arguments: [InsertionAppKind.browserBased, .browser, .terminal])
    func recognisedAppsDoNotCompareFields(kind: InsertionAppKind) {
        #expect(refusal(kind: kind, sameField: false, remembered: native, current: native) == nil)
    }

    @Test(arguments: [InsertionAppKind.browserBased, .browser, .terminal, .unrecognised])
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
        #expect(!native.isNativeText(in: .browser))
        #expect(!web.isNativeText(in: .unrecognised))
        #expect(!InsertionField(role: "AXButton", subrole: nil, attributes: []).isNativeText(in: .unrecognised))
    }

    private func page(_ role: String = "AXTextArea", id: String? = nil, inPage: Bool? = nil) -> InsertionField {
        var field = InsertionField(role: role, subrole: nil, attributes: ["AXDOMClassList"], domIdentifier: id)
        field.isInPage = inPage
        return field
    }

    @Test(arguments: [InsertionAppKind.browserBased, .browser, .unrecognised])
    func aClearlyDifferentWebFieldIsRefused(kind: InsertionAppKind) {
        func moved(_ remembered: InsertionField, _ current: InsertionField) -> InsertionRefusal? {
            refusal(kind: kind, sameField: false, remembered: remembered, current: current)
        }
        #expect(moved(page(), page("AXTextField")) == .otherField)
        #expect(moved(page(id: "prompt-textarea"), page(id: "search")) == .otherField)
        #expect(moved(page(inPage: true), page(inPage: false)) == .otherField)
        #expect(moved(page("AXWebArea", inPage: true), page("AXTextField", inPage: false)) == .otherField)
    }

    @Test(arguments: [InsertionAppKind.browserBased, .browser, .unrecognised])
    func aRecreatedWebFieldIsNotRefused(kind: InsertionAppKind) {
        func recreated(_ remembered: InsertionField?, _ current: InsertionField?) -> InsertionRefusal? {
            refusal(kind: kind, sameField: false, remembered: remembered, current: current)
        }
        #expect(recreated(page(), page()) == nil)
        #expect(recreated(page(id: "composer"), page(id: "composer")) == nil)
        #expect(recreated(page(id: "composer"), page()) == nil)
        #expect(recreated(page(id: ""), page(id: "composer")) == nil)
        #expect(recreated(page(inPage: nil), page(inPage: true)) == nil)
        #expect(recreated(page("AXWindow", inPage: false), page(inPage: true)) == nil)
        #expect(recreated(page("AXGroup"), page()) == nil)
        #expect(recreated(page(), page("AXGroup")) == nil)
        #expect(recreated(page("AXComboBox"), page()) == nil)
        #expect(recreated(page(), nil) == nil)
    }

    @Test(arguments: [(":r1f:", ":r2a:"), (":ra:", ":rb:"), ("field-12", "field-13"), ("«r5»", "«r7»"), ("_r_a_", "_r_b_"), ("radix-ab", "radix-cd")])
    func generatedIdentifiersAreNotEvidence(first: String, second: String) {
        #expect(refusal(kind: .browserBased, sameField: false, remembered: page(id: first), current: page(id: second)) == nil)
    }

    @Test func theSameElementIsNeverAnotherField() {
        #expect(refusal(kind: .browser, sameField: true, remembered: page(id: "a"), current: page("AXTextField", id: "b")) == nil)
    }
}
