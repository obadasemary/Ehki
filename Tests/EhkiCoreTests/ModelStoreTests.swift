import CryptoKit
import Foundation
import EhkiCore
import Network
import Testing

private final class FileServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "file-server")
    private let content: Data
    private let sendOnly: Int?
    private let ignoresRange: Bool
    private(set) var ranges: [String?] = []

    init(content: Data, sendOnly: Int? = nil, ignoresRange: Bool = false) throws {
        self.content = content
        self.sendOnly = sendOnly
        self.ignoresRange = ignoresRange
        listener = try NWListener(using: .tcp, on: .any)
    }

    func start() async -> URL {
        listener.newConnectionHandler = { [self] connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                let range = request.split(separator: "\r\n").first { $0.lowercased().hasPrefix("range: bytes=") }
                    .map { String($0.dropFirst("range: bytes=".count).dropLast()) }
                self.ranges.append(range)
                let offset = self.ignoresRange ? 0 : range.flatMap(Int.init) ?? 0
                let body = self.content[offset...]
                let status = range != nil && !self.ignoresRange ? "206 Partial Content" : "200 OK"
                let head = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + body.prefix(self.sendOnly ?? body.count), completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
        return await withCheckedContinuation { continuation in
            listener.stateUpdateHandler = { [listener] state in
                if state == .ready {
                    continuation.resume(returning: URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/model")!)
                }
            }
            listener.start(queue: queue)
        }
    }

    deinit { listener.cancel() }
}

struct ModelStoreTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "ehki-tests-\(UUID().uuidString)")
    private let content = Data((0..<400_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    private func package(_ url: URL, sha: String? = nil) -> ModelPackage {
        let sha = sha ?? SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        return ModelPackage(folder: "m", files: [ModelFile(name: "m.gguf", url: url, bytes: Int64(content.count), sha256: sha)])
    }

    @Test func downloadsAndChecks() async throws {
        let server = try FileServer(content: content)
        let package = self.package(await server.start())
        let store = ModelStore(folder: folder)
        #expect(!store.isInstalled(package))
        try await store.install(package) { _ in }
        #expect(store.isInstalled(package))
        #expect(try Data(contentsOf: store.location(of: package.files[0], in: package)) == content)
        try await store.remove(package)
        #expect(!store.isInstalled(package))
    }

    @Test(arguments: [false, true])
    func continuesAnInterruptedDownload(serverIgnoresRange: Bool) async throws {
        let store = ModelStore(folder: folder)
        try FileManager.default.createDirectory(at: folder.appending(path: "m"), withIntermediateDirectories: true)
        try content.prefix(150_000).write(to: folder.appending(path: "m/m.gguf.part"))
        let whole = try FileServer(content: content, ignoresRange: serverIgnoresRange)
        let package = self.package(await whole.start())
        #expect(!store.isInstalled(package))
        try await store.install(package) { _ in }
        #expect(whole.ranges == ["150000"])
        #expect(try Data(contentsOf: store.location(of: package.files[0], in: package)) == content)
    }

    @Test func aPausedDownloadIsMeasuredAndCanBeThrownAway() async throws {
        let store = ModelStore(folder: folder)
        let package = self.package(URL(string: "http://127.0.0.1:1/x")!)
        #expect(store.downloadedPart(of: package) == 0)
        try FileManager.default.createDirectory(at: folder.appending(path: "m"), withIntermediateDirectories: true)
        try content.prefix(100_000).write(to: folder.appending(path: "m/m.gguf.part"))
        #expect(store.downloadedPart(of: package) == 0.25)
        #expect(!store.isInstalled(package))
        try await store.remove(package)
        #expect(store.downloadedPart(of: package) == 0)
    }

    @Test func anInterruptedDownloadIsAnError() async throws {
        let server = try FileServer(content: content, sendOnly: 150_000)
        let package = self.package(await server.start())
        let store = ModelStore(folder: folder)
        await #expect(throws: (any Error).self) { try await store.install(package) { _ in } }
        #expect(!store.isInstalled(package))
    }

    @Test func aDamagedFileIsNeverInstalled() async throws {
        let server = try FileServer(content: content)
        let package = self.package(await server.start(), sha: String(repeating: "0", count: 64))
        let store = ModelStore(folder: folder)
        await #expect(throws: ModelStoreError.badChecksum) { try await store.install(package) { _ in } }
        #expect(!store.isInstalled(package))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "m").path).isEmpty)
    }

    @Test func aFullDiskIsReportedFirst() async throws {
        let store = ModelStore(folder: folder, freeSpace: { _ in 5 })
        let package = self.package(URL(string: "http://127.0.0.1:1/x")!)
        await #expect(throws: ModelStoreError.notEnoughSpace(needed: 400_000)) { try await store.install(package) { _ in } }
    }

    @Test(arguments: [ModelPackage.qwenCleo, .cohere, .gemma])
    func everyModelFileIsPinned(package: ModelPackage) {
        for file in package.files {
            #expect(file.url.scheme == "https")
            #expect(file.url.lastPathComponent == file.name)
            #expect(file.url.pathComponents.contains { $0.count == 40 && $0.allSatisfy(\.isHexDigit) })
            #expect(file.sha256.count == 64)
            #expect(file.bytes > 0)
        }
    }
}
