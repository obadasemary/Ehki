import CryptoKit
@testable import Ehki
import EhkiCore
import EhkiTranslation
import Foundation
import Testing

private actor NoMicrophone: Recording {
    func start() {}
    func stop() -> [Float] { [] }
}

@MainActor
final class UpdateButtonsTests {
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = URL.temporaryDirectory.appending(path: "ehki-updates-\(UUID().uuidString)")
    private var time = Date(timeIntervalSince1970: 1_800_000_000)

    init() { defaults = UserDefaults(suiteName: suite)! }

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
        try? FileManager.default.removeItem(at: folder)
    }

    private func tool(_ updater: DemoUpdater) -> ToolUpdate {
        ToolUpdate(.claudeCode, updater: updater, defaults: defaults) { [unowned self] in time }
    }

    private func claude(_ updater: DemoUpdater, _ service: DemoTranslation = DemoTranslation()) throws -> TranslationAccount {
        try #require(Translation(ways: [.claudeCode: .program(service)], updates: [.claudeCode: updater], defaults: defaults) { _ in }.account(.claudeCode))
    }

    @Test func aToolThatIsNotConnectedIsNeverAskedAbout() async throws {
        let updater = DemoUpdater()
        let account = try claude(updater)
        await account.start()
        await account.lookForUpdates()
        #expect(await updater.checks == 0 && account.toolUpdate?.installed == nil)
    }

    @Test func connectingOrStartingDoesNotLookForAnUpdate() async throws {
        let updater = DemoUpdater()
        let account = try claude(updater, DemoTranslation(name: "~/.local/bin/claude"))
        account.connect()
        await account.waitUntilDone()
        let later = try claude(updater, DemoTranslation(name: "~/.local/bin/claude"))
        await later.start()
        #expect(later.isConnected)
        #expect(await updater.checks == 0)
    }

    @Test func theNewestVersionIsAskedForOnceADay() async throws {
        let updater = DemoUpdater()
        let tool = tool(updater)
        for _ in 0..<3 { await tool.look() }
        #expect(await updater.checks == 1 && tool.offered == ProgramVersion("2.2.0"))
        let again = self.tool(updater)
        time += 86_000
        await again.look()
        #expect(await updater.checks == 1 && again.offered == ProgramVersion("2.2.0"))
        time += 1000
        await again.look()
        #expect(await updater.checks == 2)
    }

    @Test func withoutInternetItIsNotCountedAsACheck() async {
        let updater = DemoUpdater(newest: nil)
        let tool = tool(updater)
        await tool.look()
        await tool.look()
        #expect(await updater.checks == 2 && tool.offered == nil && tool.installed?.version == ProgramVersion("2.1.0"))
    }

    @Test func nothingIsOfferedWhenItIsTheNewest() async {
        let tool = tool(DemoUpdater("2.2.0"))
        await tool.look()
        #expect(tool.offered == nil)
    }

    @Test func updatingHappensOnlyWhenAskedAndBringsTheNewModels() async throws {
        let updater = DemoUpdater()
        let account = try claude(updater)
        account.connect()
        await account.waitUntilDone()
        await account.lookForUpdates()
        #expect(await updater.updates == 0)
        let tool = try #require(account.toolUpdate)
        account.updateTool()
        account.updateTool()
        #expect(tool.state == .updating && tool.offered == nil)
        await tool.waitUntilDone()
        #expect(await updater.updates == 1)
        #expect(tool.state == .updated && tool.installed?.version == ProgramVersion("2.2.0") && tool.offered == nil)
        #expect(account.isConnected && !account.models.isEmpty)
    }

    @Test func aFailureIsShownAndCanBeTriedAgain() async throws {
        let tool = tool(DemoUpdater(after: .failure(.failed)))
        await tool.look()
        tool.start {}
        await tool.waitUntilDone()
        #expect(tool.state == .failed(.failed) && tool.command == "claude update" && tool.installed?.version == ProgramVersion("2.1.0"))
        tool.start {}
        #expect(tool.state == .updating)
        await tool.waitUntilDone()
    }

    @Test func aVersionItsUpdaterDoesNotBringIsNotOfferedAgain() async throws {
        let updater = DemoUpdater(after: .success("2.1.0"))
        let tool = tool(updater)
        await tool.look()
        tool.start {}
        await tool.waitUntilDone()
        #expect(tool.state == .unchanged && tool.offered == nil)
        let again = self.tool(updater)
        await again.look()
        #expect(again.offered == nil)
    }

    @Test(arguments: [ProgramOwner.claudeApp, .unknown])
    func aToolEhkiCannotUpdateIsNeverUpdated(owner: ProgramOwner) async {
        let updater = DemoUpdater(owner: owner)
        let tool = tool(updater)
        await tool.look()
        tool.start {}
        #expect(tool.state == .idle && tool.offered != nil)
        #expect(await updater.updates == 0)
    }

    @Test func disconnectingForgetsWhatWasFound() async throws {
        let account = try claude(DemoUpdater())
        account.connect()
        await account.waitUntilDone()
        await account.lookForUpdates()
        account.disconnect()
        while account.state == .disconnecting { await Task.yield() }
        #expect(account.toolUpdate?.installed == nil)
        #expect(!defaults.dictionaryRepresentation().keys.contains { $0.contains(".update.") })
    }

    @Test func aPlaceThatIsNotRealNeverFindsTheRealTools() {
        var place = Place()
        place.listensToKeys = false
        #expect(place.programUpdates.isEmpty)
    }

    private func gemma(_ content: Data, _ url: URL) throws -> Translation {
        let sha = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        let package = ModelPackage(folder: "Gemma", files: [ModelFile(name: "model.gguf", url: url, bytes: Int64(content.count), sha256: sha)])
        let gemma = Gemma(store: ModelStore(folder: folder), executable: URL(filePath: "/usr/bin/false"), package: package)
        return Translation(ways: [.gemma: .download(gemma)], defaults: defaults) { _ in }
    }

    @Test func gemmaKeepsTranslatingWhileANewerOneDownloads() async throws {
        let (old, new) = (Data(repeating: 1, count: 300_000), Data(repeating: 2, count: 400_000))
        let servers = try [SlowFile(old, stalls: false), SlowFile(new, stalls: true)]
        let first = try gemma(old, await servers[0].start())
        first.account(.gemma)?.connect()
        await first.account(.gemma)?.waitUntilDone()
        #expect(first.account(.gemma)?.modelUpdate?.state == ModelUpdate.State.none)

        let second = try gemma(new, await servers[1].start())
        await second.start()
        second.isOn = true
        let account = try #require(second.account(.gemma))
        let update = try #require(account.modelUpdate)
        #expect(account.isConnected && update.state == .offered(0))
        update.start()
        let deadline = ContinuousClock.now + .seconds(10)
        while servers[1].offsets.isEmpty, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(200))
        #expect(account.isConnected && second.writesEnglish)
        #expect(try Data(contentsOf: folder.appending(path: "Gemma/model.gguf")) == old)
        update.pause()
        await update.waitUntilDone()
        guard case let .offered(part) = update.state else {
            Issue.record("\(update.state)")
            return
        }
        #expect(part > 0)
        servers[1].stopStalling()
        update.start()
        await update.waitUntilDone()
        #expect(update.state == .done && account.isConnected && second.writesEnglish)
        #expect(try Data(contentsOf: folder.appending(path: "Gemma/model.gguf")) == new)
        await update.check()
        #expect(update.state == ModelUpdate.State.none)
    }

    @Test func anOlderListenerStaysInUseAndOffersAnUpdate() async throws {
        let library = MemoryLibrary()
        let place = Place(
            folder: folder, defaults: defaults, listensToKeys: false, openLibrary: { library }, setLibraryAside: {}, canListen: { false },
            canType: { false }, microphones: { [] }, defaultMicrophone: { nil }, makeRecorder: { _, _ in NoMicrophone() },
            makeMeter: { _, _ in NoMicrophone() }
        )
        let home = folder.appending(path: "Models/Cohere")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: home.appending(path: ModelPackage.cohere.files[0].name))
        try Data(#"{"\#(ModelPackage.cohere.files[0].name)":{"bytes":3,"sha256":"old"}}"#.utf8).write(to: home.appending(path: "checked.json"))
        let model = AppModel(place: place)
        model.settings.listener = .cohere
        #expect(model.isInstalled(.cohere) && model.listener == .cohere)
        let update = try #require(model.modelUpdates[.cohere])
        await update.check()
        #expect(update.state == .offered(0))
        #expect(model.modelUpdates[.qwenCleo]?.state == ModelUpdate.State.none)
        model.remove(.cohere)
        let deadline = ContinuousClock.now + .seconds(10)
        while model.isInstalled(.cohere), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!FileManager.default.fileExists(atPath: home.path) && model.listener == .tinyASR)
    }
}
