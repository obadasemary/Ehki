import Foundation

public struct InsertionField: Equatable, Sendable {
    public let isPassword: Bool
    private let isText: Bool
    private let isWebContent: Bool

    public init(role: String?, subrole: String?, attributes: [String]) {
        isPassword = subrole == "AXSecureTextField"
        isText = role.map(["AXTextField", "AXTextArea", "AXComboBox"].contains) ?? false
        isWebContent = attributes.contains("AXDOMClassList") || attributes.contains("AXDOMIdentifier")
    }

    public func isNativeText(in kind: InsertionAppKind) -> Bool {
        kind == .unrecognised && isText && !isWebContent
    }
}

public enum InsertionRefusal: String, Sendable {
    case noTarget
    case otherApp
    case otherWindow
    case otherField
    case passwordField
    case secureInput
    case notEditable
    case unconfirmed
    case noKeyEvents
}

public struct InsertionCheck: Sendable {
    public var kind: InsertionAppKind
    public var sameApp: Bool
    public var sameWindow: Bool?
    public var sameField: Bool
    public var remembered: InsertionField?
    public var current: InsertionField?
    public var secureInputBlocks: Bool

    public init(
        kind: InsertionAppKind, sameApp: Bool, sameWindow: Bool?, sameField: Bool,
        remembered: InsertionField?, current: InsertionField?, secureInputBlocks: Bool
    ) {
        self.kind = kind
        self.sameApp = sameApp
        self.sameWindow = sameWindow
        self.sameField = sameField
        self.remembered = remembered
        self.current = current
        self.secureInputBlocks = secureInputBlocks
    }

    public var refusal: InsertionRefusal? {
        if !sameApp { return .otherApp }
        if current?.isPassword == true { return .passwordField }
        if secureInputBlocks { return .secureInput }
        if sameWindow == false { return .otherWindow }
        if remembered?.isNativeText(in: kind) == true, !sameField { return .otherField }
        return nil
    }
}
