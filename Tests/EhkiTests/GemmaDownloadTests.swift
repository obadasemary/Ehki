import CryptoKit
@testable import Ehki
import EhkiCore
import EhkiTranslation
import Foundation
import Network
import Testing

private final class SlowFile: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "slow-file")
    private let content: Data
    private var stalls: Bool
    private var starts: [Int] = []

    init(_ content: Data, stalls: Bool) throws {
        self.content = content
        self.stalls = stalls
        listener = try NWListener(using: .tcp, on: .any)
    }

    deinit { listener.cancel() }

    var offsets: [Int] { queue.sync { starts } }
    func stopStalling() { queue.sync { stalls = false } }

    func start() async -> URL {
        listener.newConnectionHandler = { [weak self, queue] connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                guard let self else { return }
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                let start = request.firstMatch(of: /(?i)range: bytes=([0-9]+)-/).flatMap { Int($0.output.1) }
                self.starts.append(start ?? 0)
                let body = self.content[(start ?? 0)...]
                let head = "HTTP/1.1 \(start == nil ? "200 OK" : "206 Partial Content")\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                let stalls = self.stalls
                connection.send(content: Data(head.utf8) + (stalls ? body.prefix(150_000) : body), completion: .contentProcessed { _ in
                    if !stalls { connection.cancel() }
                })
            }
        }
        return await withCheckedContinuation { continuation in
            listener.stateUpdateHandler = { [listener] state in
                if state == .ready { continuation.resume(returning: URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/model.gguf")!) }
            }
            listener.start(queue: queue)
        }
    }
}

@MainActor
final class GemmaDownloadTests {
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = URL.temporaryDirectory.appending(path: "ehki-gemma-\(UUID().uuidString)")
    private let content = Data((0..<400_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    init() { defaults = UserDefaults(suiteName: suite)! }

    isolated deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
        try? FileManager.default.removeItem(at: folder)
    }

    private func account(_ url: URL, sha: String? = nil) throws -> TranslationAccount {
        let sha = sha ?? SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        let package = ModelPackage(folder: "Gemma", files: [ModelFile(name: "model.gguf", url: url, bytes: Int64(content.count), sha256: sha)])
        let gemma = Gemma(store: ModelStore(folder: folder), executable: URL(filePath: "/usr/bin/false"), package: package)
        return try #require(Translation(ways: [.gemma: .download(gemma)], defaults: defaults) { _ in }.account(.gemma))
    }

    @Test func aPausedDownloadContinuesAndIsRemoved() async throws {
        let server = try SlowFile(content, stalls: true)
        let gemma = try account(await server.start())
        let part = folder.appending(path: "Gemma/model.gguf.part")
        gemma.connect()
        let deadline = ContinuousClock.now + .seconds(10)
        while ((try? Data(contentsOf: part).count) ?? 0) < 150_000, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        gemma.cancelConnecting()
        await gemma.waitUntilDone()
        #expect(gemma.state == .disconnected && gemma.trouble == nil && gemma.canBeRemoved)
        #expect(gemma.downloaded == 0.375)
        server.stopStalling()
        gemma.connect()
        await gemma.waitUntilDone()
        #expect(server.offsets == [0, 150_000])
        #expect(gemma.state == .connected("Gemma 4 12B"))
        #expect(try Data(contentsOf: folder.appending(path: "Gemma/model.gguf")) == content)
        gemma.disconnect()
        while gemma.state == .disconnecting { await Task.yield() }
        #expect(gemma.state == .disconnected && !gemma.canBeRemoved)
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "Gemma").path))
    }

    @Test func aDamagedDownloadIsThrownAway() async throws {
        let server = try SlowFile(content, stalls: false)
        let gemma = try account(await server.start(), sha: String(repeating: "0", count: 64))
        gemma.connect()
        await gemma.waitUntilDone()
        #expect(gemma.trouble == .download(.damaged) && gemma.downloaded == 0 && !gemma.isConnected)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["EHKI_GEMMA"] != nil)) func theRealModelTranslatesFromTheSettings() async throws {
        let models = try #require(ProcessInfo.processInfo.environment["EHKI_GEMMA"])
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let gemma = Gemma(store: ModelStore(folder: URL(filePath: models)), executable: root.appending(path: "Vendor/llama/llama-server"))
        let translation = Translation(ways: [.gemma: .download(gemma)], defaults: defaults) { _ in }
        await translation.start()
        translation.isOn = true
        let translator = try #require(translation.translator)
        await translator.prepare()
        #expect(try await translator.translate("الاجتماع الساعة 5:30").contains("5:30"))
        await translation.stop()
        #expect(await !gemma.server.isRunning)
    }
}
