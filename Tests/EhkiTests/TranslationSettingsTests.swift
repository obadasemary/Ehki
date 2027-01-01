@testable import Ehki
import EhkiCore
import EhkiTranslation
import Foundation
import Testing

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
        Translation(service: service, defaults: defaults) { _ in }
    }

    private func connected(_ service: DemoTranslation) async -> Translation {
        let translation = translation(service)
        translation.connect()
        await translation.waitUntilDone()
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
        #expect(translation.state == .connected("someone@example.com"))
        #expect(translation.isWelcoming)
        #expect(!translation.isOn)
        #expect(translation.translator == nil)
        #expect(translation.models.count == 2)
        #expect(translation.model?.id == "first")
    }

    @Test func theChosenModelIsUsedAndRemembered() async throws {
        let service = DemoTranslation()
        let translation = await connected(service)
        translation.isOn = true
        translation.model = translation.models[1]
        _ = try await translation.translator?.translate("نص")
        #expect(await service.usedModels == ["second"])
        let later = self.translation(service)
        await later.start()
        #expect(later.writesEnglish && later.isConnected)
        #expect(later.model?.id == "second")
        #expect(!later.isWelcoming)
    }

    @Test func theLowestThinkingIsUsedUntilThePersonChooses() async {
        let service = DemoTranslation()
        let translation = await connected(service)
        #expect(translation.effort == .low)
        translation.effort = .high
        let later = self.translation(service)
        #expect(later.effort == .high)
        later.model = TranslationModel(id: "other", name: "Other", efforts: [.minimal, .low])
        #expect(later.effort == .minimal)
    }

    @Test func aModelSavedByAnOlderEhkiStillOpens() throws {
        defaults.set(Data(#"{"id":"first","name":"GPT Example","effort":"low"}"#.utf8), forKey: "translationModel")
        let model = try #require(translation(DemoTranslation()).model)
        #expect(model.id == "first" && model.effort == .low && model.efforts.isEmpty)
    }

    @Test(arguments: [true, false])
    func disconnectingTurnsItOff(isConfirmed: Bool) async {
        let translation = await connected(DemoTranslation(isConfirmed: isConfirmed))
        translation.isOn = true
        translation.disconnect()
        while translation.state == .disconnecting { await Task.yield() }
        #expect(translation.state == .disconnected)
        #expect(!translation.isOn && translation.translator == nil)
        #expect(translation.trouble == (isConfirmed ? nil : .notConfirmed))
    }

    @Test func anEndedSignInIsShown() async {
        defaults.set(true, forKey: "hasConnectedChatGPT")
        defaults.set(true, forKey: "translatesToEnglish")
        let translation = translation(DemoTranslation(name: "someone@example.com", problem: TranslationProblem.signedOut))
        await translation.start()
        #expect(translation.isConnected)
        await #expect(throws: TranslationProblem.signedOut) { try await translation.translator?.translate("نص") }
        #expect(translation.state == .disconnected)
        #expect(translation.translator != nil)
    }

    @Test func aFailedSignInIsExplained() async {
        let translation = await connected(DemoTranslation(problem: SignInProblem.declined))
        #expect(translation.state == .disconnected)
        #expect(translation.trouble == .signIn(.declined))
        #expect(!translation.hasConnectedBefore)
    }

    @Test func nothingAboutTheAccountIsInTheSettingsFile() async {
        _ = await connected(DemoTranslation())
        let saved = String(describing: UserDefaults.standard.persistentDomain(forName: suite) ?? [:])
        #expect(!saved.contains("someone@example.com"))
    }
}
