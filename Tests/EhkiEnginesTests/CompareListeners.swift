import EhkiCore
@testable import EhkiEngines
import Foundation
import Testing

private let settings = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: settings["EHKI_COMPARE"] != nil || settings["EHKI_TIME"] != nil))
struct CompareListeners {
    private struct Line: Encodable {
        let file: String
        var text: [String: String] = [:]
        var seconds: [String: Double] = [:]
    }

    @Test(.enabled(if: settings["EHKI_COMPARE"] != nil)) func writesWhatEachListenerHears() async throws {
        let list = try String(contentsOfFile: #require(settings["EHKI_COMPARE"]), encoding: .utf8)
        let output = URL(filePath: try #require(settings["EHKI_WRITE_TO"]))
        let tiny = TinyASREngine(models: Fixtures.tinyASRModels)
        let helper = Fixtures.listener(speechModel: URL(filePath: settings["EHKI_COHERE"] ?? "/"))
        let cohere = CohereDictation(helper: helper)
        try await tiny.prepare()
        try await cohere.prepare()
        FileManager.default.createFile(atPath: output.path, contents: nil)
        let file = try FileHandle(forWritingTo: output)
        for path in list.split(separator: "\n").map(String.init) {
            let source = AudioFileSource(URL(filePath: path))
            let samples = try source.samples(in: 0..<source.sampleCount)
            var line = Line(file: path)
            func time(_ name: String, _ work: () async throws -> String) async {
                let start = ContinuousClock.now
                line.text[name] = (try? await work()) ?? "<failed>"
                line.seconds[name] = (ContinuousClock.now - start) / .seconds(1)
            }
            await time("tiny") { try await tiny.transcribe(samples, language: .automatic) }
            let isArabic = TextDirection(of: line.text["tiny"] ?? "") == .rightToLeft
            await time("cohere") { try await cohere.transcribe(samples, language: isArabic ? .arabic : .automatic) }
            await time("tiny-arabic") { try await tiny.transcribe(samples, language: .arabic) }
            await time("cohere-arabic") { try await cohere.transcribe(samples, language: .arabic) }
            if settings["EHKI_RAW"] != nil {
                for language in SpokenLanguage.allCases {
                    await time(language.rawValue) {
                        let heard = try await helper.hear(samples, language: language)
                        return heard.isComplete ? heard.text : "<cut>" + heard.text
                    }
                }
            }
            try file.write(contentsOf: JSONEncoder().encode(line) + Data("\n".utf8))
        }
        await helper.stop()
    }

    @Test(.enabled(if: settings["EHKI_TIME"] != nil)) @MainActor func secondsFromReleaseToText() async throws {
        let tiny = TinyASREngine(models: Fixtures.tinyASRModels)
        try await tiny.prepare()
        for path in try #require(settings["EHKI_TIME"]).split(separator: ":").map(String.init) {
            let source = AudioFileSource(URL(filePath: path))
            let samples = try source.samples(in: 0..<source.sampleCount)
            for listener in [Listener.tinyASR, .cohere] {
                let helper = Fixtures.listener(speechModel: URL(filePath: settings["EHKI_COHERE"] ?? "/"))
                let inserter = Inserter()
                let session = DictationSession(
                    recorder: Clip(samples: samples), tinyASR: tiny, large: [.cohere: CohereDictation(helper: helper)], inserter: inserter
                ) { DictationOptions(listener: listener, language: .automatic, cleanup: Cleanup(words: WordList(own: []))) }
                for turn in 0..<6 {
                    session.begin()
                    if turn == 0 { try await Task.sleep(for: .seconds(Double(samples.count) / Double(Audio.sampleRate))) }
                    try await Task.sleep(for: .milliseconds(100))
                    let released = ContinuousClock.now
                    session.finish()
                    await session.waitUntilDone()
                    let took = (try #require(inserter.at) - released) / .seconds(1)
                    print("TIME", URL(filePath: path).lastPathComponent, listener, turn == 0 ? "first" : "next", String(format: "%.2f", took), session.phase)
                }
                await helper.stop()
            }
        }
    }
}

private actor Clip: Recording {
    let samples: [Float]
    init(samples: [Float]) { self.samples = samples }
    func start() {}
    func stop() -> [Float] { samples }
}

@MainActor
private final class Inserter: Inserting {
    let lastPlace = TypingPlace()
    var at: ContinuousClock.Instant?
    func rememberTarget() {}
    func insert(_: String) -> InsertionResult {
        at = .now
        return .inserted
    }
}
