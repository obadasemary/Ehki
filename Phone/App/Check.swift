#if EHKI_CHECK
import CryptoKit
import EhkiCore
import EhkiKeyboard
import EhkiLibrary
import Foundation
import Synchronization
import UIKit

@MainActor
enum Check {
    private static let root = URL.cachesDirectory.appending(path: "EhkiCheck", directoryHint: .isDirectory)
    private static let recorder = ClipRecorder()
    private static let born = ContinuousClock.now

    static func model() -> AppModel? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--check"), index + 1 < arguments.count else { return nil }
        let name = arguments[index + 1]
        let suite = "ehki.check"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "finishedSetup")
        defaults.set(true, forKey: "choseLook")
        defaults.set("en", forKey: "interfaceLanguage")
        defaults.set("cohere", forKey: "appListener")
        for old in ["Library", "check.jsonl"] { try? FileManager.default.removeItem(at: root.appending(path: old)) }
        try? FileManager.default.createDirectory(at: root.appending(path: "Shared"), withIntermediateDirectories: true)
        let key = SymmetricKey(size: .bits256)
        var place = PhonePlace()
        place.folder = root
        place.defaults = defaults
        place.shared = SharedFolder(root.appending(path: "Shared"))
        place.outboxKey = { key }
        place.openLibrary = { [root] in try EncryptedLibrary(folder: root.appending(path: "Library"), key: key) }
        place.setLibraryAside = {}
        place.iCloud = nil
        place.canListen = { true }
        place.makeRecorder = { recorder }
        let model = AppModel(place: place)
        Task { await run(name, model) }
        return model
    }

    private static func note(_ event: String, _ fields: [String: Any] = [:]) {
        var line = fields
        line["event"] = event
        line["at"] = (born.duration(to: .now) / .seconds(1) * 100).rounded() / 100
        guard let data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
        let file = root.appending(path: "check.jsonl")
        if !FileManager.default.fileExists(atPath: file.path) { FileManager.default.createFile(atPath: file.path, contents: nil) }
        guard let handle = try? FileHandle(forWritingTo: file) else { return }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data + Data([10]))
        try? handle.close()
    }

    private static var used: Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return status == KERN_SUCCESS ? Int(info.phys_footprint >> 20) : 0
    }

    private static func run(_ name: String, _ model: AppModel) async {
        if name == "clean" {
            try? FileManager.default.removeItem(at: root)
            UserDefaults.standard.removePersistentDomain(forName: "ehki.check")
            exit(0)
        }
        UIApplication.shared.isIdleTimerDisabled = true
        try? await Task.sleep(for: .seconds(1))
        note("start", [
            "isOffered": model.cohereDownload != nil, "memory": ProcessInfo.processInfo.physicalMemory, "chosen": model.listener.rawValue,
            "heat": ProcessInfo.processInfo.thermalState.rawValue, "used": used,
        ])
        guard let cohere = model.cohere, model.listener == .cohere else { return note("finished", ["why": "Cohere is not ready"]) }
        let start = ContinuousClock.now
        do { try await cohere.prepare() } catch { note("load failed", ["why": String(describing: error)]) }
        note("loaded", ["seconds": start.duration(to: .now) / .seconds(1), "used": used])
        for clip in ["s5", "s10", "s30", "s60"] { await dictate(clip, model) }
        model.memoryIsShort()
        try? await Task.sleep(for: .milliseconds(500))
        note("memory was short", ["isLoaded": await cohere.isLoaded, "used": used])
        await dictate("s10", model)
        note("ready to leave")
        for _ in 0..<40 where !model.leftWhileWriting { await dictate("s60", model) }
        note("left", ["isLoaded": await cohere.isLoaded, "state": UIApplication.shared.applicationState.rawValue, "used": used])
        await dictate("s5", model)
        while UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .milliseconds(200)) }
        note("came back")
        for _ in 0..<2 { await dictate("s10", model) }
        await model.history.waitUntilDone()
        let saved = try? await model.history.inLibrary { try await $0.dictations(matching: "", before: nil, limit: .max) }
        note("history", ["saved": saved?.count ?? -1, "written": written])
        note("finished", ["isLoaded": await cohere.isLoaded])
        model.willExit()
        exit(0)
    }

    private static var written = 0

    private static func dictate(_ clip: String, _ model: AppModel) async {
        recorder.load(root.appending(path: "\(clip).wav"))
        let start = ContinuousClock.now
        model.session.begin()
        try? await Task.sleep(for: .milliseconds(300))
        model.session.finish()
        await model.session.waitUntilDone()
        var line: [String: Any] = [
            "clip": clip, "seconds": (start.duration(to: .now) / .seconds(1) * 100).rounded() / 100 - 0.3, "text": model.session.lastText ?? "",
            "state": UIApplication.shared.applicationState.rawValue, "left": model.leftWhileWriting, "used": used,
        ]
        if case let .finished(.written(_, usedBackup)) = model.session.phase {
            line["writer"] = usedBackup ? "TinyASR" : "Cohere"
            written += 1
        }
        note("dictated", line)
    }
}

private final class ClipRecorder: PhoneRecording {
    private let samples = Mutex<[Float]>([])
    var loudness: Float { 0.4 }
    var seconds: Double { samples.withLock { Double($0.count) / Double(Audio.sampleRate) } }

    func load(_ file: URL) {
        let data = (try? Data(contentsOf: file)) ?? Data()
        let start = data.range(of: Data("data".utf8)).map { $0.upperBound + 4 } ?? data.endIndex
        let found = Data(data[start...]).withUnsafeBytes { raw in raw.bindMemory(to: Int16.self).map { Float($0) / 32_768 } }
        samples.withLock { $0 = found }
    }

    func start() async throws {}
    func stop() async -> [Float] { samples.withLock { $0 } }
}
#endif
