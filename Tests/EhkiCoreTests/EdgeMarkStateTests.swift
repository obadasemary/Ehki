import EhkiCore
import Testing

struct EdgeMarkStateTests {
    private func state(_ phase: DictationSession.Phase = .idle, listen: Bool = true, type: Bool = true, blocked: Bool = false) -> EdgeMarkState {
        EdgeMarkState(phase: phase, canListen: listen, canType: type, isKeyboardBlocked: blocked)
    }

    @Test func itFollowsTheDictation() {
        #expect(state() == .ready)
        #expect(state(.starting) == .starting)
        #expect(state(.listening) == .listening)
        #expect(state(.working) == .writing)
        #expect(state(.finished(.written(.pasted, usedBackup: false))) == .ready)
    }

    @Test func itSaysWhatStopsItTheMicrophoneFirst() {
        #expect(state(listen: false, type: false, blocked: true) == .blocked(.microphone))
        #expect(state(type: false, blocked: true) == .blocked(.accessibility))
        #expect(state(blocked: true) == .blocked(.keyboard))
        #expect(state(.finished(.noSpeech), blocked: true) == .blocked(.keyboard))
    }

    @Test(arguments: [DictationSession.Phase.starting, .listening])
    func aBlockedKeyboardNeverHidesAnOpenMicrophone(phase: DictationSession.Phase) {
        #expect(state(phase, type: false, blocked: true).click == .toggle)
    }

    @Test func aClickStartsStopsOrOpensTheRightPlace() {
        #expect(EdgeMarkState.ready.click == .toggle)
        #expect(EdgeMarkState.listening.click == .toggle)
        #expect(EdgeMarkState.writing.click == nil)
        #expect(EdgeMarkState.blocked(.accessibility).click == .fix(.accessibility))
        #expect(EdgeMarkState.blocked(.keyboard).click == .toggle)
    }

    @Test func itNeverSpeaksWhileThePillDoes() {
        #expect(EdgeMarkState.speaks(phase: .idle, isHinting: false))
        #expect(!EdgeMarkState.speaks(phase: .idle, isHinting: true))
        for phase in [DictationSession.Phase.starting, .listening, .working, .finished(.cancelled)] {
            #expect(!EdgeMarkState.speaks(phase: phase, isHinting: false))
        }
    }
}
