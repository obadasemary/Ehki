import CryptoKit
import Foundation
import EhkiCore
import Network
import Testing

final class FileServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "file-server")
    private let content: Data
    private let sendOnly: Int?
    private let ignoresRange: Bool
    private let holdsFirst: Bool
    private(set) var ranges: [String?] = []

    init(content: Data, sendOnly: Int? = nil, ignoresRange: Bool = false, holdsFirst: Bool = false) throws {
        self.content = content
        self.sendOnly = sendOnly
        self.ignoresRange = ignoresRange
        self.holdsFirst = holdsFirst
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
                let isHeld = self.holdsFirst && self.ranges.count == 1
                let offset = self.ignoresRange ? 0 : range.flatMap(Int.init) ?? 0
                let body = self.content[offset...]
                let status = range != nil && !self.ignoresRange ? "206 Partial Content" : "200 OK"
                let head = "HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(head.utf8) + body.prefix(!self.holdsFirst || isHeld ? self.sendOnly ?? body.count : body.count), completion: .contentProcessed { _ in
                    if !isHeld { connection.cancel() }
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

    private static func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private func two(_ first: (URL, Data), _ second: (URL, Data), sha: String? = nil) -> ModelPackage {
        ModelPackage(folder: "m", files: [
            ModelFile(name: "a.gguf", url: first.0, bytes: Int64(first.1.count), sha256: Self.sha(first.1)),
            ModelFile(name: "b.gguf", url: second.0, bytes: Int64(second.1.count), sha256: sha ?? Self.sha(second.1)),
        ])
    }

    private func contents(_ store: ModelStore, _ package: ModelPackage) throws -> [Data] {
        try package.files.map { try Data(contentsOf: store.location(of: $0, in: package)) }
    }

    private var homes: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }

    @Test func aNewerPinOffersAnUpdateAndKeepsTheOldFilesUntilEveryNewOneIsChecked() async throws {
        let (same, old, new) = (Data("projector".utf8), Data(content), Data(content.reversed()))
        let servers = try [FileServer(content: same), FileServer(content: old), FileServer(content: new, sendOnly: 150_000), FileServer(content: new)]
        var urls: [URL] = []
        for server in servers { urls.append(await server.start()) }
        let store = ModelStore(folder: folder)
        let before = two((urls[0], same), (urls[1], old))
        try await store.install(before) { _ in }
        #expect(store.state(of: before) == .current && store.updatePart(of: before) == nil)

        let after = two((urls[0], same), (urls[2], new))
        #expect(store.state(of: after) == .outdated && store.isInstalled(after) && store.updatePart(of: after) == 0)
        await #expect(throws: (any Error).self) { try await store.install(after) { _ in } }
        #expect(store.state(of: after) == .outdated && store.isInstalled(after))
        #expect(try contents(store, after) == [same, old])
        let part = try #require(store.updatePart(of: after))
        let kept = Int((part * Double(same.count + new.count)).rounded()) - same.count
        #expect(kept > 0 && kept <= 150_000)

        let working = two((urls[0], same), (urls[3], new))
        try await store.install(working) { _ in }
        #expect(servers[3].ranges == ["\(kept)"] && servers[0].ranges.count == 1)
        #expect(try contents(store, working) == [same, new])
        #expect(store.state(of: working) == .current && homes == ["m"])
        try await store.install(working) { _ in }
        #expect(servers[3].ranges.count == 1)
    }

    @Test func aDamagedUpdateLeavesTheOldFilesWorking() async throws {
        let (same, old, new) = (Data("projector".utf8), Data(content), Data(content.reversed()))
        let servers = try [FileServer(content: same), FileServer(content: old), FileServer(content: new)]
        var urls: [URL] = []
        for server in servers { urls.append(await server.start()) }
        let store = ModelStore(folder: folder)
        try await store.install(two((urls[0], same), (urls[1], old))) { _ in }
        let damaged = two((urls[0], same), (urls[2], new), sha: String(repeating: "0", count: 64))
        await #expect(throws: ModelStoreError.badChecksum) { try await store.install(damaged) { _ in } }
        #expect(store.state(of: damaged) == .outdated)
        #expect(try contents(store, damaged) == [same, old])
        try await store.remove(damaged)
        #expect(homes.isEmpty && store.state(of: damaged) == .absent)
    }

    @Test func anUpdateNeedsRoomForBothFiles() async throws {
        let server = try FileServer(content: content)
        let package = self.package(await server.start())
        try await ModelStore(folder: folder).install(package) { _ in }
        let newer = self.package(package.files[0].url, sha: String(repeating: "1", count: 64))
        let store = ModelStore(folder: folder, freeSpace: { _ in 5 })
        await #expect(throws: ModelStoreError.notEnoughSpace(needed: 400_000)) { try await store.install(newer) { _ in } }
        #expect(store.isInstalled(newer))
    }

    @Test func filesFromBeforeUpdatesExistedAreRecordedAndCountAsCurrent() async throws {
        let package = self.package(URL(string: "http://127.0.0.1:1/x")!)
        let store = ModelStore(folder: folder)
        try FileManager.default.createDirectory(at: folder.appending(path: "m"), withIntermediateDirectories: true)
        try content.write(to: folder.appending(path: "m/m.gguf"))
        try FileManager.default.createDirectory(at: folder.appending(path: "m.next-old"), withIntermediateDirectories: true)
        #expect(store.state(of: package) == .current)
        await store.settle(package)
        #expect(homes == ["m"])
        #expect(store.state(of: self.package(package.files[0].url, sha: String(repeating: "1", count: 64))) == .outdated)
    }

    @Test(arguments: [400_000, 300_000])
    func filesOfTheFirstEhkiAreOutdatedEvenIfNoEhkiInBetweenWasOpened(newSize: Int) async throws {
        let new = Data(repeating: 7, count: newSize)
        let server = try FileServer(content: new)
        let first = self.package(URL(string: "http://127.0.0.1:1/x")!)
        let newer = ModelPackage(
            folder: "m", files: [ModelFile(name: "m.gguf", url: await server.start(), bytes: Int64(newSize), sha256: Self.sha(new))],
            firstFiles: first.files
        )
        try FileManager.default.createDirectory(at: folder.appending(path: "m"), withIntermediateDirectories: true)
        try content.write(to: folder.appending(path: "m/m.gguf"))
        let store = ModelStore(folder: folder)
        #expect(store.state(of: newer) == .outdated)
        await store.settle(newer)
        #expect(store.state(of: newer) == .outdated)
        try await store.install(newer) { _ in }
        #expect(store.state(of: newer) == .current)
        #expect(try contents(store, newer) == [new])
    }

    @Test func theFirstPinsAreNeverForgotten() {
        #expect(ModelPackage.qwenCleo.firstFiles.map { $0.sha256.prefix(8) } == ["0e6c7fc0", "688edc53"])
        #expect(ModelPackage.cohere.firstFiles.map { $0.sha256.prefix(8) } == ["5541edf2"])
        #expect(ModelPackage.gemma.firstFiles.map { $0.sha256.prefix(8) } == ["93567e57"])
    }

    @Test func aHalfDownloadOfAnOlderPinIsNotContinued() async throws {
        let old = Data(content.reversed())
        let cut = try FileServer(content: old, sendOnly: 150_000)
        let whole = try FileServer(content: content)
        let store = ModelStore(folder: folder)
        let first = self.package(await cut.start(), sha: Self.sha(old))
        await #expect(throws: (any Error).self) { try await store.install(first) { _ in } }
        let second = self.package(await whole.start())
        try await store.install(second) { _ in }
        #expect(whole.ranges == [nil])
        #expect(try contents(store, second) == [content])
    }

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

    @Test func filesKeepTheirNamesOnDiskInEveryEhki() {
        #expect(ModelPackage.qwenCleo.files.map(\.name) == ["mmproj-qwencleo-asr-f16.gguf", "qwencleo-asr-q8_0.gguf"])
        #expect(ModelPackage.cohere.files.map(\.name) == ["cohere-transcribe-2.0-Q8_0.gguf"])
        #expect(ModelPackage.gemma.files.map(\.name) == ["gemma-4-12b-it-qat-q4_0.gguf"])
    }

    @Test(arguments: [ModelPackage.qwenCleo, .cohere, .gemma])
    func everyModelFileIsPinned(package: ModelPackage) {
        for file in package.files {
            #expect(file.url.scheme == "https")
            #expect(file.url.pathComponents.contains { $0.count == 40 && $0.allSatisfy(\.isHexDigit) })
            #expect(file.sha256.count == 64)
            #expect(file.bytes > 0)
        }
    }
}
