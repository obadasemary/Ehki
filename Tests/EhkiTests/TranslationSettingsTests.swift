@testable import Ehki
import EhkiCore
import EhkiTranslation
import Foundation
import Testing

extension Translation {
    fileprivate var chatGPT: TranslationAccount { account(.chatGPT)! }
}

@MainActor
final class TranslationSettingsTests {
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private func translation(_ service: DemoTranslation) -> Translation {
        Translation(ways: [.chatGPT: .browser(service)], defaults: defaults) { _ in }
    }

    private func connected(_ service: DemoTranslation) async -> Translation {
        let translation = translation(service)
        translation.chatGPT.connect()
        await translation.chatGPT.waitUntilDone()
        return translation
    }

    @Test func nothingHappensUntilThePersonAsks() async {
        let service = DemoTranslation(name: "someone@example.com")
        let translation = translation(service)
        await translation.start()
        #expect(!translation.isOn && !translation.writesEnglish)
        #expect(translation.translator == nil)
        #expect(await service.accountReads == 0)
    }

    @Test func connectingDoesNotTurnItOn() async {
        let translation = await connected(DemoTranslation())
        #expect(translation.chatGPT.state == .connected("someone@example.com"))
        #expect(translation.chatGPT.isWelcoming)
        #expect(!translation.isOn)
        #expect(translation.translator == nil)
        #expect(translation.chatGPT.models.count == 2)
        #expect(translation.chatGPT.model?.id == "first")
    }

    @Test func theSignInPageIsClosedWhateverHappens() async {
        for problem in [nil, SignInProblem.declined] {
            let translation = translation(DemoTranslation(problem: problem))
            var ends = 0
            translation.chatGPT.onSignInEnd = { ends += 1 }
            translation.chatGPT.connect()
            await translation.chatGPT.waitUntilDone()
            #expect(ends == 1)
        }
    }

    @Test func aPageThatCannotOpenSaysSoAndAClosedOneDoesNot() async {
        for problem in [nil, SignInProblem.failed] {
            let translation = translation(DemoTranslation(problem: CancellationError()))
            translation.chatGPT.connect()
            translation.cancelConnecting(because: problem)
            await translation.chatGPT.waitUntilDone()
            #expect(translation.chatGPT.state == .disconnected)
            #expect(translation.chatGPT.trouble == problem.map { .signIn($0) })
        }
    }

    @Test func theChosenModelIsUsedAndRemembered() async throws {
        let service = DemoTranslation()
        let translation = await connected(service)
        translation.isOn = true
        translation.chatGPT.model = translation.chatGPT.models[1]
        _ = try await translation.translator?.translate("نص")
        #expect(await service.usedModels == ["second"])
        let later = self.translation(service)
        await later.start()
        #expect(later.writesEnglish && later.chatGPT.isConnected)
        #expect(later.chatGPT.model?.id == "second")
        #expect(!later.chatGPT.isWelcoming)
    }

    @Test func theLowestThinkingIsUsedUntilThePersonChooses() async {
        let service = DemoTranslation()
        let translation = await connected(service)
        #expect(translation.chatGPT.effort == .low)
        translation.chatGPT.effort = .high
        let later = self.translation(service)
        #expect(later.chatGPT.effort == .high)
        later.chatGPT.model = TranslationModel(id: "other", name: "Other", efforts: [.minimal, .low])
        #expect(later.chatGPT.effort == .minimal)
    }

    @Test func aModelSavedByAnOlderEhkiStillOpens() throws {
        defaults.set(Data(#"{"id":"first","name":"GPT Example","effort":"low"}"#.utf8), forKey: "translationModel")
        let model = try #require(translation(DemoTranslation()).chatGPT.model)
        #expect(model.id == "first" && model.effort == .low && model.efforts.isEmpty)
    }

    @Test(arguments: [true, false])
    func disconnectingTurnsItOff(isConfirmed: Bool) async {
        let translation = await connected(DemoTranslation(isConfirmed: isConfirmed))
        translation.isOn = true
        translation.chatGPT.disconnect()
        while translation.chatGPT.state == .disconnecting { await Task.yield() }
        #expect(translation.chatGPT.state == .disconnected)
        #expect(!translation.isOn && translation.translator == nil)
        #expect(translation.chatGPT.trouble == (isConfirmed ? nil : .notConfirmed))
    }

    @Test func anEndedSignInIsShown() async {
        defaults.set(true, forKey: "hasConnectedChatGPT")
        defaults.set(true, forKey: "translatesToEnglish")
        let translation = translation(DemoTranslation(name: "someone@example.com", problem: TranslationProblem.signedOut))
        await translation.start()
        #expect(translation.chatGPT.isConnected)
        await #expect(throws: TranslationProblem.signedOut) { try await translation.translator?.translate("نص") }
        #expect(translation.chatGPT.state == .disconnected)
        #expect(translation.translator != nil)
    }

    @Test func aFailedSignInIsExplained() async {
        let translation = await connected(DemoTranslation(problem: SignInProblem.declined))
        #expect(translation.chatGPT.state == .disconnected)
        #expect(translation.chatGPT.trouble == .signIn(.declined))
        #expect(!translation.chatGPT.hasConnectedBefore)
    }

    @Test func nothingAboutTheAccountIsInTheSettingsFile() async {
        _ = await connected(DemoTranslation())
        let saved = String(describing: UserDefaults.standard.persistentDomain(forName: suite) ?? [:])
        #expect(!saved.contains("someone@example.com"))
    }
}
