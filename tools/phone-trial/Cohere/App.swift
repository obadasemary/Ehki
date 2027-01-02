import AVFoundation
import CryptoKit
import CTranscribe
import SwiftUI
import UIKit

@main
struct CohereTrial: App {
    @State private var work = Work.shared

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 24) {
                Text("Ehki trial").font(.largeTitle.bold())
                Text(work.title).font(.title2)
                Text(work.line).font(.body.monospaced()).multilineTextAlignment(.center)
                Text("This closes by itself. No need to press anything.").foregroundStyle(.secondary)
            }
            .padding()
            .onAppear { work.start() }
        }
    }
}

@Observable
final class Work {
    static let shared = Work()
    var title = "Starting"
    var line = ""
    private var begun = false
    private var player: AVAudioPlayer?
    private var weight: UnsafeMutableRawPointer?
    private let model = URL.cachesDirectory.appending(path: "model.gguf")
    private let bytes = 2_352_361_856
    private let arguments = CommandLine.arguments

    private func value(_ name: String) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    func start() {
        guard !begun else { return }
        begun = true
        Log.shared = Log(URL.documentsDirectory.appending(path: (value("--name") ?? "idle") + ".jsonl").path)
        Log.shared.heard = { text in DispatchQueue.main.async { self.line = text } }
        for (name, word) in [
            (UIApplication.didEnterBackgroundNotification, "went back"), (UIApplication.willEnterForegroundNotification, "came front"),
            (UIApplication.willResignActiveNotification, "not active"), (UIApplication.didReceiveMemoryWarningNotification, "memory warning"),
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in Log.shared.add(word) }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
        let memory = Memory.read()
        let space = try? URL.cachesDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
        Log.shared.add("start", [
            "limit": (memory.used + memory.free).rounded(), "spaceGB": (space ?? 0) / 1_000_000_000, "heat": ProcessInfo.processInfo.thermalState.rawValue,
            "battery": Int(UIDevice.current.batteryLevel * 100), "charging": UIDevice.current.batteryState.rawValue, "saving": ProcessInfo.processInfo.isLowPowerModeEnabled,
        ])
        if arguments.contains("--clear") {
            let before = Store.names().count
            Store.clear()
            Log.shared.add("cleared", ["before": before, "after": Store.names().count])
        }
        if let seconds = value("--hold").flatMap(Double.init) {
            title = "Keeping the screen on"
            awake(seconds)
            if let size = value("--weight").flatMap(Int.init) {
                weight = malloc(size << 20)
                arc4random_buf(weight, size << 20)
                Log.shared.add("weight", ["size": size])
            }
            return
        }
        guard let kind = value("--run") else { return }
        title = "Listening test: \(kind)"
        awake(1500)
        Thread { self.beat() }.start()
        let thread = Thread { self.test(kind) }
        thread.qualityOfService = .userInitiated
        thread.stackSize = 8 << 20
        thread.start()
    }

    private func awake(_ seconds: Double) {
        UIApplication.shared.isIdleTimerDisabled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            UIApplication.shared.isIdleTimerDisabled = false
            Log.shared.add("screen may sleep")
        }
    }

    private func beat() {
        while true {
            Log.shared.add("beat", ["processor": processorSeconds().rounded(), "heat": ProcessInfo.processInfo.thermalState.rawValue, "behind": behind])
            Thread.sleep(forTimeInterval: 5)
        }
    }

    private var behind: Bool { DispatchQueue.main.sync { UIApplication.shared.applicationState == .background } }

    private func wait(_ seconds: Int, until done: () -> Bool) -> Bool {
        for _ in 0..<seconds * 4 {
            if done() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return false
    }

    private func playSilence() {
        let rate = 16000
        var file = Data("RIFF".utf8)
        func number<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { file.append(contentsOf: $0) } }
        number(UInt32(36 + rate * 2))
        file.append(Data("WAVEfmt ".utf8))
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(rate)); number(UInt32(rate * 2)); number(UInt16(2)); number(UInt16(16))
        file.append(Data("data".utf8))
        number(UInt32(rate * 2))
        file.append(Data(count: rate * 2))
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(data: file)
            player?.numberOfLoops = -1
            Log.shared.add("silence", ["playing": player?.play() ?? false])
        } catch {
            Log.shared.add("silence failed", ["why": String(describing: error)])
        }
    }

    private func clip(_ name: String) -> [Float] { samples(Bundle.main.url(forResource: name, withExtension: "wav")!) }

    private func all(_ engine: Engine, _ place: String) -> Bool {
        ["s5", "s10", "s30", "s60"].map { engine.hear($0, clip($0), place) }.allSatisfy { $0 }
    }

    private func finish() {
        Log.shared.add("finished")
        _exit(0)
    }

    private func checksum() {
        guard let handle = try? FileHandle(forReadingFrom: model) else { return }
        var hash = SHA256()
        while autoreleasepool(invoking: {
            guard let part = try? handle.read(upToCount: 8 << 20), !part.isEmpty else { return false }
            hash.update(data: part)
            return true
        }) {}
        Log.shared.add("checksum", ["sha256": hash.finalize().map { String(format: "%02x", $0) }.joined()])
    }

    private func test(_ kind: String) {
        Engine.watchMessages()
        let ready = wait(1200) { (try? FileManager.default.attributesOfItem(atPath: model.path)[.size] as? Int) == bytes }
        guard ready else { Log.shared.add("no model"); return finish() }
        let metal = kind.hasPrefix("metal")
        guard let engine = Engine(model.path, metal ? TRANSCRIBE_BACKEND_METAL : TRANSCRIBE_BACKEND_CPU, metal ? "metal" : "cpu") else { return finish() }
        if kind.hasSuffix("load") {
            engine.hear("s10", clip("s10"), "front")
            checksum()
            return finish()
        }
        let ten = clip("s10")
        if !kind.hasSuffix("pace") {
            _ = all(engine, "front")
            if !metal {
                for threads in [2, 4, 6] as [Int32] where engine.open(threads) { engine.hear("s10", ten, "front", ["threads": Int(threads)]) }
                _ = engine.open(0)
            }
            if metal { for turn in 1...20 { engine.hear("s10", ten, "front", ["turn": turn]) } }
        }
        DispatchQueue.main.sync { playSilence() }
        Log.shared.add("ready for background")
        guard wait(240, until: { behind }) else { Log.shared.add("never went back"); return finish() }
        Thread.sleep(forTimeInterval: 3)
        if kind == "metal-pace" {
            engine.hear("s5", clip("s5"), "behind")
            if let second = Engine(model.path, TRANSCRIBE_BACKEND_CPU, "cpu beside metal") { pace(second) }
            frontAgain(engine)
        } else if kind == "cpu-pace" {
            pace(engine)
            quiet()
        } else if metal {
            background(engine)
        } else {
            processorBehind(engine, ten)
        }
    }

    private func processorBehind(_ engine: Engine, _ ten: [Float]) {
        _ = all(engine, "behind")
        for threads in [2, 6] as [Int32] where engine.open(threads) { engine.hear("s10", ten, "behind", ["threads": Int(threads)]) }
        _ = engine.open(0)
        for turn in 1...20 { engine.hear("s10", ten, "behind", ["turn": turn]) }
        quiet()
    }

    private func pace(_ engine: Engine) {
        for (name, turns, twice) in [("s10", 8, false), ("s10", 8, true), ("s30", 4, true)] {
            let sound = clip(name)
            for turn in 1...turns {
                Thread.sleep(forTimeInterval: Double(sound.count) / 16000)
                engine.hear(name, sound, "paced", twice: twice, ["turn": turn])
            }
        }
    }

    private func quiet() {
        Log.shared.add("background done")
        DispatchQueue.main.sync { player?.stop(); try? AVAudioSession.sharedInstance().setActive(false) }
        Log.shared.add("silence stopped")
        Thread.sleep(forTimeInterval: 90)
        finish()
    }

    private func background(_ engine: Engine) {
        let good = all(engine, "behind")
        if good {
            for turn in 1...20 { engine.hear("s10", clip("s10"), "behind", ["turn": turn]) }
        } else {
            if let second = Engine(model.path, TRANSCRIBE_BACKEND_CPU, "cpu beside metal") { _ = all(second, "behind") }
            if let fresh = Engine(model.path, TRANSCRIBE_BACKEND_METAL, "metal loaded behind") { fresh.hear("s5", clip("s5"), "behind") }
        }
        frontAgain(engine)
    }

    private func frontAgain(_ engine: Engine) {
        Log.shared.add("background done")
        guard wait(240, until: { !behind }) else { Log.shared.add("never came front"); return finish() }
        Thread.sleep(forTimeInterval: 2)
        engine.hear("s10", clip("s10"), "front again")
        if let fresh = Engine(model.path, TRANSCRIBE_BACKEND_METAL, "metal reloaded") { fresh.hear("s10", clip("s10"), "front again") }
        finish()
    }
}
