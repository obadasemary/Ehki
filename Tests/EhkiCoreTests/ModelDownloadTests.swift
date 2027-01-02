import CryptoKit
import EhkiCore
import Foundation
import Testing

@MainActor
struct ModelDownloadTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "ehki-tests-\(UUID().uuidString)")
    private let content = Data((0..<400_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    private func package(at url: URL, sha: String? = nil) -> ModelPackage {
        let right = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        return ModelPackage(folder: "m", files: [ModelFile(name: "a.gguf", url: url, bytes: Int64(content.count), sha256: sha ?? right)])
    }

    private func wait(until done: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(30)
        while !done(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(10)) }
        #expect(done())
    }

    private func downloadHeldHalfway() async throws -> (ModelDownload, FileServer, ModelStore) {
        let server = try FileServer(content: content, sendOnly: 150_000, holdsFirst: true)
        let package = package(at: await server.start())
        let store = ModelStore(folder: folder)
        let download = ModelDownload(package, in: store)
        download.start()
        try await wait { store.downloadedPart(of: package) == 0.375 }
        return (download, server, store)
    }

    @Test func nothingIsDownloadedUntilItIsAskedFor() async throws {
        let server = try FileServer(content: content)
        let download = ModelDownload(package(at: await server.start()), in: ModelStore(folder: folder))
        download.wentAway()
        download.cameBack()
        await download.waitUntilDone()
        #expect(download.state == .absent(0))
        #expect(server.ranges.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func itInstallsSaysSoAndStaysOutOfBackups() async throws {
        let server = try FileServer(content: content)
        let download = ModelDownload(package(at: await server.start()), in: ModelStore(folder: folder))
        var installs = 0
        var running: [Bool] = []
        download.onInstall = { installs += 1 }
        download.onRunning = { running.append($0) }
        download.start()
        #expect(download.state == .running(0))
        await download.waitUntilDone()
        #expect(download.state == .installed && download.trouble == nil)
        #expect(installs == 1 && running == [true, false])
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func aPauseLastsUntilItIsAskedToGoOn() async throws {
        let (download, server, _) = try await downloadHeldHalfway()
        download.pause()
        await download.waitUntilDone()
        #expect(download.state == .absent(0.375) && download.trouble == nil)
        download.wentAway()
        download.cameBack()
        #expect(download.state == .absent(0.375))
        download.start()
        #expect(download.state == .running(0.375))
        await download.waitUntilDone()
        #expect(download.isInstalled)
        #expect(server.ranges == [nil, "150000"])
    }

    @Test func leavingEhkiStopsItAndComingBackContinuesFromThere() async throws {
        let (download, server, _) = try await downloadHeldHalfway()
        download.wentAway()
        await download.waitUntilDone()
        #expect(download.state == .absent(0.375) && download.trouble == nil)
        download.cameBack()
        #expect(download.state == .running(0.375))
        await download.waitUntilDone()
        #expect(download.isInstalled)
        #expect(server.ranges == [nil, "150000"])
    }

    @Test func aQuickTripAwayStillContinues() async throws {
        let (download, _, _) = try await downloadHeldHalfway()
        download.wentAway()
        download.cameBack()
        try await wait { download.isInstalled }
    }

    @Test func aPauseWhileAwayIsAPause() async throws {
        let (download, _, _) = try await downloadHeldHalfway()
        download.wentAway()
        download.pause()
        download.cameBack()
        await download.waitUntilDone()
        #expect(download.state == .absent(0.375))
    }

    @Test func aFullDeviceIsSaidBeforeAnythingIsAsked() async throws {
        let server = try FileServer(content: content)
        let download = ModelDownload(package(at: await server.start()), in: ModelStore(folder: folder, freeSpace: { _ in 1_000_000_000 }))
        download.start()
        await download.waitUntilDone()
        #expect(download.trouble == .noSpace && download.state == .absent(0))
        #expect(server.ranges.isEmpty)
    }

    @Test func aDamagedFileAndALostConnectionAreSaid() async throws {
        let damaged = try FileServer(content: content)
        let first = ModelDownload(package(at: await damaged.start(), sha: "00"), in: ModelStore(folder: folder.appending(path: "1")))
        first.start()
        await first.waitUntilDone()
        #expect(first.trouble == .damaged && first.state == .absent(0))
        let lost = try FileServer(content: content, sendOnly: 100_000)
        let second = ModelDownload(package(at: await lost.start()), in: ModelStore(folder: folder.appending(path: "2")))
        second.start()
        await second.waitUntilDone()
        guard case let .absent(part) = second.state else { return #expect(Bool(false)) }
        #expect(second.trouble == .stopped && part <= 0.25)
    }

    @Test func removingStopsItsUseFirstAndCanThrowAwayAHalf() async throws {
        let server = try FileServer(content: content)
        let package = package(at: await server.start())
        let store = ModelStore(folder: folder)
        let wasThere = Found()
        let download = ModelDownload(package, in: store) { await wasThere.set(store.isInstalled(package)) }
        download.start()
        await download.waitUntilDone()
        download.remove()
        download.wentAway()
        download.cameBack()
        await download.waitUntilDone()
        #expect(await wasThere.value)
        #expect(download.state == .absent(0) && server.ranges.count == 1)

        let (half, _, _) = try await downloadHeldHalfway()
        half.pause()
        await half.waitUntilDone()
        half.remove()
        await half.waitUntilDone()
        #expect(half.state == .absent(0))
    }
}

private actor Found {
    private(set) var value = false
    func set(_ new: Bool) { value = new }
}
