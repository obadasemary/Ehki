import EhkiCore
import Testing

struct FirstRunFlowTests {
    private func started(listen: Bool, type: Bool) -> FirstRunFlow {
        var flow = FirstRunFlow()
        flow.check(canListen: listen, canType: type)
        return flow
    }

    @Test(arguments: [
        (false, false, FirstRunFlow.Step.look), (false, true, .look), (true, false, .accessibility), (true, true, .tryIt),
    ])
    func itStartsWhereThePersonIs(listen: Bool, type: Bool, step: FirstRunFlow.Step) {
        #expect(started(listen: listen, type: type).step == step)
    }

    @Test func aStepWaitsForItsPermission() {
        var flow = started(listen: false, type: false)
        flow.goOn(canListen: false, canType: false)
        #expect(flow.step == .microphone)
        flow.goOn(canListen: false, canType: false)
        #expect(flow.step == .microphone)
        flow.check(canListen: true, canType: false)
        flow.goOn(canListen: true, canType: false)
        #expect(flow.step == .accessibility)
        flow.goOn(canListen: true, canType: false)
        #expect(flow.step == .accessibility)
        flow.goBack()
        #expect(flow.step == .microphone)
        flow.goBack()
        flow.goBack()
        #expect(flow.step == .look)
    }

    @Test func theSwitchOpensTheLastStep() {
        var flow = started(listen: true, type: false)
        flow.follow(.allowed, turnedOn: true)
        #expect(flow.step == .tryIt)
    }

    @Test func itWaitsForTheKeysBeforeTheLastStep() {
        var flow = started(listen: true, type: false)
        flow.follow(.starting, turnedOn: true)
        flow.follow(.keysFailed, turnedOn: false)
        #expect(flow.step == .accessibility)
        flow.follow(.allowed, turnedOn: false)
        #expect(flow.step == .tryIt)
    }

    @Test func goingBackToAnAllowedStepStaysThere() {
        var flow = started(listen: true, type: true)
        flow.goBack()
        flow.follow(.allowed, turnedOn: false)
        #expect(flow.step == .accessibility)
        flow.goOn(canListen: true, canType: true)
        #expect(flow.step == .tryIt)
    }

    @Test func aLostPermissionGoesBackToItsStep() {
        var flow = started(listen: true, type: true)
        flow.check(canListen: true, canType: false)
        #expect(flow.step == .accessibility)
        flow = started(listen: true, type: true)
        flow.check(canListen: false, canType: true)
        #expect(flow.step == .microphone)
    }

    @Test(arguments: [
        (DictationSession.Outcome.written(.inserted, usedBackup: false), true, FirstRunFlow.Trial.arrived),
        (.written(.inserted, usedBackup: true), true, .arrived),
        (.written(.inserted, usedBackup: false), false, .missedTheBox),
        (.written(.pasted, usedBackup: false), false, .missedTheBox),
        (.written(.refused, usedBackup: false), true, .missedTheBox),
        (.written(.unconfirmed, usedBackup: false), false, .missedTheBox),
        (.noSpeech, true, .heardNothing), (.microphoneFailed, true, .heardNothing),
        (.cancelled, true, .ready), (.listenerFailed, true, .ready),
    ])
    func onlyTextInTheBoxFinishes(outcome: DictationSession.Outcome, inBox: Bool, trial: FirstRunFlow.Trial) {
        var flow = started(listen: true, type: true)
        flow.hear(.finished(outcome), inBox: inBox)
        #expect(flow.trial == trial)
        flow.hear(.idle, inBox: inBox)
        #expect(flow.trial == trial)
        flow.hear(.starting, inBox: inBox)
        #expect(flow.trial == (trial == .arrived ? .arrived : .ready))
    }

    @Test func aDictationBeforeTheLastStepDoesNotCount() {
        var flow = started(listen: true, type: false)
        flow.hear(.finished(.written(.inserted, usedBackup: false)), inBox: true)
        #expect(flow.trial == .ready)
    }
}
