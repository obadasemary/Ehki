public enum EdgeMarkState: Equatable, Sendable {
    public enum Block: Equatable, Sendable {
        case microphone
        case accessibility
        case keyboard
    }

    public enum Click: Equatable, Sendable {
        case toggle
        case fix(Block)
    }

    case ready
    case starting
    case listening
    case writing
    case blocked(Block)

    public init(phase: DictationSession.Phase, canListen: Bool, canType: Bool, isKeyboardBlocked: Bool) {
        self = switch phase {
        case .starting: .starting
        case .listening: .listening
        case .working: .writing
        case .idle, .finished:
            if !canListen { .blocked(.microphone) }
            else if !canType { .blocked(.accessibility) }
            else if isKeyboardBlocked { .blocked(.keyboard) }
            else { .ready }
        }
    }

    public var click: Click? {
        switch self {
        case .ready, .starting, .listening, .blocked(.keyboard): .toggle
        case .writing: nil
        case let .blocked(block): .fix(block)
        }
    }

    public static func speaks(phase: DictationSession.Phase, isHinting: Bool) -> Bool { phase == .idle && !isHinting }
}
