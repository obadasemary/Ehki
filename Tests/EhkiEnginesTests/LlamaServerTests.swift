import EhkiCore
@testable import EhkiEngines
import Foundation
import Testing

struct LlamaServerTests {
    private final class Helper {
        let folder = URL.temporaryDirectory.appending(path: "ehki-helper-\(UUID().uuidString)")
        let server: LlamaServer

        init(_ script: String, idleLimit: Duration = .seconds(60)) throws {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: "helper")
            try Data("#!/bin/sh\n\(script)\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
            server = LlamaServer(executable: file, arguments: [], idleLimit: idleLimit)
        }

        deinit { try? FileManager.default.removeItem(at: folder) }

        static let answering = #"""
        while [ "$1" != "--port" ]; do shift; done
        exec /usr/bin/perl -MIO::Socket::INET -e '
          sleep 1;
          my $s = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => $ARGV[0], Listen => 5, ReuseAddr => 1) or die;
          while (my $c = $s->accept) { while (<$c>) { last if /^\r\n$/ } print $c "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok"; close $c }
        ' "$2"
        """#
    }

    private func waitUntilStopped(_ server: LlamaServer) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while await server.isRunning, ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aCallerCanStopWaitingWhileTheSharedLoadContinues() async throws {
        let helper = try Helper(Helper.answering)
        let server = helper.server
        let first = Task { try await server.use { _ in } }
        let second = Task { try await server.use { $0.key } }
        try await Task.sleep(for: .milliseconds(200))
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        #expect(await server.isRunning)
        let key = try await second.value
        #expect(try await server.use { $0.key } == key)
        await server.stop()
    }

    @Test func aNewerModelIsLoadedOnlyAfterTheWorkInHand() async throws {
        let helper = try Helper(Helper.answering)
        let server = helper.server
        let key = try await server.use { connection in
            await server.modelChanged()
            #expect(await server.isRunning)
            return connection.key
        }
        #expect(await !server.isRunning)
        #expect(try await server.use { $0.key } != key)
        await server.modelChanged()
        #expect(await !server.isRunning)
    }

    @Test func theLoadSurvivesWhenItsOnlyCallerStopsWaiting() async throws {
        let helper = try Helper(Helper.answering)
        let only = Task { try await helper.server.use { _ in } }
        try await Task.sleep(for: .milliseconds(200))
        only.cancel()
        _ = await only.result
        #expect(await helper.server.isRunning)
        try await helper.server.use { _ in }
        await helper.server.stop()
    }

    @Test func aHelperThatQuitsWithNobodyWaitingIsStartedAgain() async throws {
        let helper = try Helper("[ -e \"$0.once\" ] || { touch \"$0.once\"; sleep 0.5; exit 1; }\n" + Helper.answering)
        let only = Task { try await helper.server.use { _ in } }
        try await Task.sleep(for: .milliseconds(200))
        only.cancel()
        _ = await only.result
        await waitUntilStopped(helper.server)
        try await helper.server.use { _ in }
        #expect(await helper.server.isRunning)
        await helper.server.stop()
    }

    @Test func aKeptHelperDoesNotStopWhenIdleUntilItIsLetGo() async throws {
        let helper = try Helper(Helper.answering, idleLimit: .milliseconds(200))
        await helper.server.keepLoaded(true)
        try await helper.server.use { _ in }
        try await Task.sleep(for: .milliseconds(500))
        #expect(await helper.server.isRunning)
        await helper.server.keepLoaded(false)
        await waitUntilStopped(helper.server)
        #expect(await !helper.server.isRunning)
    }

    @Test @MainActor func theDictationIsWrittenInTimeWhileQwenCleoIsStillLoading() async throws {
        let helper = try Helper("exec sleep 60")
        let model = helper.folder.appending(path: "model")
        try Data().write(to: model)
        let qwenCleo = QwenCleoEngine(executable: helper.folder.appending(path: "helper"), model: model, projector: model)
        let inserter = Inserter()
        let session = DictationSession(
            recorder: Microphone(), tinyASR: Quick(), large: [.qwenCleo: qwenCleo], inserter: inserter, patience: .milliseconds(300)
        ) { DictationOptions(listener: .qwenCleo, language: .automatic, cleanup: Cleanup(words: WordList(own: []))) }
        let start = ContinuousClock.now
        session.begin()
        session.finish()
        await session.waitUntilDone()
        #expect(ContinuousClock.now - start < .seconds(20))
        #expect(inserter.texts == ["quick"])
        #expect(session.isListenerLoading)
        await qwenCleo.server.stop()
    }
}

private actor Microphone: Recording {
    func start() {}
    func stop() -> [Float] { [0.1] }
}

private struct Quick: SpeechEngine {
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { "quick" }
}

@MainActor
private final class Inserter: Inserting {
    let lastPlace = TypingPlace()
    var texts: [String] = []
    func rememberTarget() {}
    func insert(_ text: String) -> InsertionResult {
        texts.append(text)
        return .inserted
    }
}
