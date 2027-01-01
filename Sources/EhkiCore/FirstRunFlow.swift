public struct FirstRunFlow: Equatable, Sendable {
    public enum Step: Int, CaseIterable, Sendable {
        case look
        case microphone
        case accessibility
        case tryIt
    }

    public enum Trial: Equatable, Sendable {
        case ready
        case heardNothing
        case missedTheBox
        case arrived
    }

    public private(set) var step = Step.look
    public private(set) var trial = Trial.ready
    private var hasStarted = false
    private var movesOn = false

    public init() {}

    public mutating func check(canListen: Bool, canType: Bool) {
        if !hasStarted {
            hasStarted = true
            step = !canListen ? .look : canType ? .tryIt : .accessibility
        } else if step == .tryIt, trial != .arrived {
            if !canListen { step = .microphone } else if !canType { step = .accessibility }
        }
    }

    public mutating func follow(_ access: AccessibilityGuide.State, turnedOn: Bool) {
        guard step == .accessibility else { return }
        if turnedOn { movesOn = true }
        if access == .allowed, movesOn { go(to: .tryIt) }
    }

    public func canGoOn(canListen: Bool, canType: Bool) -> Bool {
        switch step {
        case .look: true
        case .microphone: canListen
        case .accessibility: canType
        case .tryIt: false
        }
    }

    public mutating func goOn(canListen: Bool, canType: Bool) {
        guard canGoOn(canListen: canListen, canType: canType), let next = Step(rawValue: step.rawValue + 1) else { return }
        go(to: next)
    }

    public mutating func goBack() {
        if let previous = Step(rawValue: step.rawValue - 1) { go(to: previous) }
    }

    public mutating func startOver() {
        go(to: .look)
    }

    public mutating func hear(_ phase: DictationSession.Phase, inBox: Bool) {
        guard step == .tryIt, trial != .arrived else { return }
        switch phase {
        case .starting: trial = .ready
        case .finished(.noSpeech), .finished(.microphoneFailed): trial = .heardNothing
        case .finished(.written(.inserted, _)) where inBox: trial = .arrived
        case .finished(.written): trial = .missedTheBox
        default: break
        }
    }

    private mutating func go(to step: Step) {
        self.step = step
        movesOn = false
        trial = .ready
    }
}
