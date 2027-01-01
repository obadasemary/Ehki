@testable import Ehki
import EhkiCore
import EhkiTranslation
import Foundation
import Testing

@MainActor
final class SeveralTranslatorsTests {
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() { defaults = UserDefaults(suiteName: suite)! }

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private struct Services {
        var chatGPT = DemoTranslation(name: "someone@example.com")
        var claudeCode = DemoTranslation()
        var geminiKey = DemoTranslation()
    }

    private func translation(_ services: Services) -> Translation {
        Translation(ways: [
            .chatGPT: .browser(services.chatGPT), .claudeCode: .program(services.claudeCode), .geminiKey: .key(services.geminiKey),
        ], defaults: defaults) { _ in }
    }

    private func connect(_ ids: TranslatorID..., in translation: Translation) async throws {
        for id in ids {
            let account = try #require(translation.account(id))
            if case .key = account.way { account.connect(key: "a secret key") } else { account.connect() }
            await account.waitUntilDone()
            #expect(account.isConnected)
        }
    }

    private func disconnect(_ id: TranslatorID, in translation: Translation) async throws {
        let account = try #require(translation.account(id))
        account.disconnect()
        while account.state == .disconnecting { await Task.yield() }
    }

    @Test func someoneWhoAlreadyUsesChatGPTHasNothingToRedo() async throws {
        defaults.set(true, forKey: "translatesToEnglish")
        defaults.set(true, forKey: "hasConnectedChatGPT")
        defaults.set(Data(#"{"id":"second","name":"GPT Example Small","efforts":["low","high"],"effort":"low"}"#.utf8), forKey: "translationModel")
        defaults.set("high", forKey: "translationEffort")
        let services = Services()
        let translation = translation(services)
        await translation.start()
        #expect(translation.chosenID == .chatGPT && translation.writesEnglish)
        #expect(translation.chosen.isReady && translation.chosen.effort == .high)
        #expect(translation.choices.map(\.id) == [.chatGPT])
        #expect(try await translation.translator?.translate("نص") == "In English")
        #expect(await services.chatGPT.usedModels == ["second"])
        #expect(await services.claudeCode.accountReads == 0)
        #expect(await services.geminiKey.accountReads == 0)
    }

    @Test func aSecondTranslatorDoesNotTakeOver() async throws {
        let services = Services()
        let translation = translation(services)
        try await connect(.chatGPT, in: translation)
        translation.isOn = true
        try await connect(.claudeCode, in: translation)
        #expect(translation.chosenID == .chatGPT && translation.isOn)
        #expect(translation.choices.map(\.id) == [.chatGPT, .claudeCode])
        translation.choose(.claudeCode)
        #expect(translation.isOn)
        _ = try await translation.translator?.translate("نص")
        #expect(await services.chatGPT.texts.isEmpty)
        #expect(await services.claudeCode.texts == ["نص"])
        #expect(self.translation(services).chosenID == .claudeCode)
    }

    @Test(arguments: TranslationProblem.allCases)
    func aFailureNeverReachesTheOtherTranslator(problem: TranslationProblem) async throws {
        let services = Services(chatGPT: DemoTranslation(name: "someone@example.com", problem: problem))
        defaults.set(true, forKey: "hasConnectedChatGPT")
        defaults.set(true, forKey: "translatesToEnglish")
        let translation = translation(services)
        await translation.start()
        try await connect(.claudeCode, .geminiKey, in: translation)
        for _ in 0..<2 {
            await #expect(throws: problem) { try await translation.translator?.translate("نص") }
            #expect(translation.asked == .chatGPT && translation.namedInPill == "ChatGPT")
        }
        #expect(translation.chosenID == .chatGPT && translation.writesEnglish)
        #expect(await services.claudeCode.texts.isEmpty)
        #expect(await services.geminiKey.texts.isEmpty)
    }

    @Test func removingTheChosenOneStopsSending() async throws {
        let translation = translation(Services())
        try await connect(.chatGPT, .geminiKey, in: translation)
        translation.isOn = true
        try await disconnect(.chatGPT, in: translation)
        #expect(!translation.isOn && translation.translator == nil)
        #expect(translation.chosenID == .geminiKey)
        #expect(translation.account(.geminiKey)?.isReady == true)
    }

    @Test func removingAnotherOneChangesNothing() async throws {
        let translation = translation(Services())
        try await connect(.chatGPT, .geminiKey, in: translation)
        translation.isOn = true
        try await disconnect(.geminiKey, in: translation)
        #expect(translation.isOn && translation.chosenID == .chatGPT)
        #expect(translation.account(.geminiKey)?.hasConnectedBefore == false)
    }

    @Test func switchingOffKeepsTheAccountAndStopsSending() async throws {
        let services = Services()
        let translation = translation(services)
        try await connect(.chatGPT, .claudeCode, in: translation)
        translation.choose(.claudeCode)
        translation.isOn = true
        let claude = try #require(translation.account(.claudeCode))
        claude.switchOn(false)
        #expect(claude.isConnected && !claude.isReady)
        #expect(!translation.isOn && translation.chosenID == .chatGPT)
        translation.choose(.claudeCode)
        #expect(translation.chosenID == .chatGPT)
        let later = self.translation(services)
        await later.start()
        #expect(later.account(.claudeCode)?.isSwitchedOn == false)
        #expect(later.ready.map(\.id) == [.chatGPT])
    }

    @Test func eachTranslatorKeepsItsOwnModelAndThinking() async throws {
        let services = Services()
        let translation = translation(services)
        try await connect(.chatGPT, .claudeCode, in: translation)
        let claude = try #require(translation.account(.claudeCode))
        #expect(claude.effort == .low)
        claude.effort = .medium
        claude.model = claude.models[1]
        let later = self.translation(services)
        #expect(later.account(.chatGPT)?.effort == .low)
        #expect(later.account(.chatGPT)?.model?.id == "first")
        #expect(later.account(.claudeCode)?.model?.id == "second")
    }

    @Test func aKeyIsNeverInTheSettingsFile() async throws {
        try await connect(.geminiKey, in: translation(Services()))
        let saved = String(describing: UserDefaults.standard.persistentDomain(forName: suite) ?? [:])
        #expect(saved.contains("geminiKey") && !saved.contains("a secret key"))
    }

    @Test func aPlaceThatIsNotRealHasNoRealTranslators() async {
        var place = Place()
        place.listensToKeys = false
        for id in TranslatorID.allCases { defaults.set(true, forKey: id == .chatGPT ? "hasConnectedChatGPT" : "\(id.rawValue).hasConnected") }
        let translation = Translation(ways: place.translators, defaults: defaults) { _ in }
        await translation.start()
        #expect(translation.accounts.count == TranslatorID.allCases.count)
        #expect(translation.ready.isEmpty)
    }
}
