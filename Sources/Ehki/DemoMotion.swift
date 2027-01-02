#if DEBUG
import AppKit
import EhkiCore
import SwiftUI

private actor SteadyMicrophone: Recording {
    let level: @Sendable (Float) -> Void
    private var moving: Task<Void, Never>?
    init(level: @escaping @Sendable (Float) -> Void) { self.level = level }

    func start() {
        moving = Task { [level] in
            var step = 0.0
            while !Task.isCancelled {
                level(0.01 + 0.14 * Float(abs(sin(step * 0.9) * sin(step * 0.31))))
                step += 0.25
                try? await Task.sleep(for: .milliseconds(11))
            }
        }
    }

    func stop() -> [Float] {
        moving?.cancel()
        return [Float](repeating: 0.1, count: Audio.sampleRate)
    }
}

private actor SlowEngine: SpeechEngine {
    let answer: String?
    init(answer: String?) { self.answer = answer }
    func prepare() {}

    func transcribe(_: [Float], language _: SpokenLanguage) async throws -> String {
        if let answer { return answer }
        try await Task.sleep(for: .seconds(60))
        return "hello"
    }
}

@MainActor
private final class NowhereInserter: Inserting {
    let lastPlace = TypingPlace(appName: "Notes", appBundleID: "com.apple.Notes")
    func rememberTarget() {}
    func insert(_: String) async -> InsertionResult { .inserted }
}

extension Demo {
    static func moving(
        answer: String? = nil, translator: [TranslatorID: TranslationWay]? = nil, isLocked: Bool = false
    ) -> AppModel {
        var place = place { MemoryLibrary() }
        place.translationWays = translator ?? ways()
        place.makeRecorder = { _, level in SteadyMicrophone(level: level) }
        place.present = { window, _, _ in
            window.setFrameOrigin(NSPoint(x: 40, y: 40))
            window.orderFrontRegardless()
        }
        place.showsEdgeMark = true
        let model = AppModel(place: place, inserter: NowhereInserter(), tinyASR: SlowEngine(answer: answer), keyboardIsLocked: { isLocked })
        model.settings.finishedSetup = true
        return model
    }

    static func measureMotion(_ model: AppModel) async {
        let seconds = Double(ProcessInfo.processInfo.environment["EHKI_MOTION"] ?? "") ?? 5
        model.start()
        for isOpen in ProcessInfo.processInfo.environment["EHKI_CLOSED"] != nil ? [false] : [false, true] {
            if isOpen { model.windows.show(model) }
            let name = isOpen ? "window open" : "window closed"
            await measure("\(name), waiting", seconds)
            model.toggleFromMenu()
            await measure("\(name), recording", seconds)
            model.toggleFromMenu()
            await measure("\(name), thinking", seconds)
            model.cancel()
            await measure("\(name), after cancelling", seconds, settle: 7)
        }
    }

    static func shootMenuBar(_ model: AppModel, into folder: URL) async {
        model.start()
        func shoot(_ name: String) {
            for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBar") {
                guard let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: bitmap)
                try? bitmap.representation(using: .png, properties: [:])?
                    .write(to: folder.appending(path: "menubar-\(name).png"))
            }
        }
        try? await Task.sleep(for: .seconds(1))
        shoot("1-waiting")
        model.toggleFromMenu()
        try? await Task.sleep(for: .seconds(1))
        shoot("2-recording")
        model.toggleFromMenu()
        for step in 0..<5 {
            try? await Task.sleep(for: .milliseconds(400))
            shoot("3-thinking-\(step)")
        }
        model.cancel()
        try? await Task.sleep(for: .seconds(1))
        shoot("4-after")
    }

    private static func measure(_ name: String, _ seconds: Double, settle: Double = 1.5) async {
        try? await Task.sleep(for: .seconds(settle))
        let (start, clock) = (processorTime, ContinuousClock.now)
        try? await Task.sleep(for: .seconds(seconds))
        let wall = (ContinuousClock.now - clock) / .seconds(1)
        print(name + ":", String(format: "%.1f%%", (processorTime - start) / wall * 100))
    }

    private static var processorTime: Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }
}
#endif
