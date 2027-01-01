import Foundation

public struct InsertionPrivacy: Equatable, Sendable {
    public let refusal: InsertionRefusal?

    public init(field: InsertionField?, secureInput: InsertionSecureInput, target: InsertionProcess?, isTargetKnown: Bool = true) {
        if field?.isPassword == true {
            refusal = .passwordField
        } else if let target, isTargetKnown {
            refusal = secureInput.blocks(target) ? .secureInput : nil
        } else {
            refusal = secureInput == .off ? nil : .secureInput
        }
    }

    public var isPrivate: Bool { refusal != nil }
}
