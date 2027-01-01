import Foundation

public struct InsertionField: Equatable, Sendable {
    public let isPassword: Bool
    public var isInPage: Bool?
    private let role: String?
    private let identifier: String?
    private let isWebContent: Bool
    private let isEmbeddedTerminal: Bool

    public init(role: String?, subrole: String?, attributes: [String], domIdentifier: String? = nil, domClasses: [String] = []) {
        self.role = role
        isPassword = subrole == "AXSecureTextField"
        identifier = domIdentifier.flatMap { Self.isWrittenByAPerson($0) ? $0 : nil }
        isWebContent = attributes.contains("AXDOMClassList") || attributes.contains("AXDOMIdentifier")
        isEmbeddedTerminal = domClasses.contains("xterm-helper-textarea")
    }

    private static let plainRoles: Set<String> = [
        "AXList", "AXOutline", "AXTable", "AXRow", "AXCell", "AXBrowser", "AXButton", "AXImage", "AXScrollArea", "AXToolbar", "AXMenuItem",
        "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXSlider", "AXWindow", "AXApplication",
    ]

    public func takesText(in kind: InsertionAppKind) -> Bool {
        guard kind == .unrecognised, !isWebContent, let role else { return true }
        return !Self.plainRoles.contains(role)
    }

    public var isText: Bool { role.map(["AXTextField", "AXTextArea", "AXComboBox"].contains) ?? false }

    public func isNativeText(in kind: InsertionAppKind) -> Bool {
        kind == .unrecognised && isText && !isWebContent
    }

    public func takesOneLine(in kind: InsertionAppKind) -> Bool {
        kind == .terminal || isEmbeddedTerminal || role == "AXTextField" || role == "AXComboBox"
    }

    public func clearlyDiffers(from other: InsertionField) -> Bool {
        if isInPage == true, other.isBrowserControl { return true }
        if isBrowserControl, other.isInPage == true { return true }
        guard isText, other.isText else { return false }
        if Set([role, other.role]) == ["AXTextField", "AXTextArea"] { return true }
        guard let identifier, let another = other.identifier else { return false }
        return identifier != another
    }

    private var isBrowserControl: Bool { isText && isInPage == false }

    private static func isWrittenByAPerson(_ identifier: String) -> Bool {
        guard !identifier.isEmpty, !identifier.hasPrefix("_r_"), !identifier.hasPrefix("radix-") else { return false }
        return identifier.unicodeScalars.allSatisfy { $0 == "-" || $0 == "_" || ("a"..."z").contains($0) || ("A"..."Z").contains($0) }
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
    public var privacy: InsertionPrivacy

    public init(
        kind: InsertionAppKind, sameApp: Bool, sameWindow: Bool?, sameField: Bool,
        remembered: InsertionField?, current: InsertionField?, privacy: InsertionPrivacy
    ) {
        self.kind = kind
        self.sameApp = sameApp
        self.sameWindow = sameWindow
        self.sameField = sameField
        self.remembered = remembered
        self.current = current
        self.privacy = privacy
    }

    public var refusal: InsertionRefusal? {
        if !sameApp { return .otherApp }
        if let refusal = privacy.refusal { return refusal }
        if sameWindow == false { return .otherWindow }
        if sameField { return nil }
        if remembered?.isNativeText(in: kind) == true { return .otherField }
        if let remembered, let current, current.clearlyDiffers(from: remembered) { return .otherField }
        return nil
    }
}
