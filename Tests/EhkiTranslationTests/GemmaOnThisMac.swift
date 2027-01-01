import EhkiCore
import EhkiEngines
@testable import EhkiTranslation
import Foundation
import Testing

private let settings = ProcessInfo.processInfo.environment

@Suite(.serialized, .enabled(if: settings["EHKI_GEMMA"] != nil))
@MainActor
struct GemmaOnThisMac {
    private struct Line: Codable {
        let id: String
        let text: String
    }

    private struct Result: Encodable {
        let id: String
        let spoken: String
        let english: String
        let written: String
        let problem: String?
        let seconds: Double
    }

    private static let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func gemma(idleLimit: Duration = .seconds(900)) throws -> Gemma {
        Gemma(
            store: ModelStore(folder: URL(filePath: try #require(settings["EHKI_GEMMA"]))),
            executable: root.appending(path: "Vendor/llama/llama-server"), idleLimit: idleLimit
        )
    }

    private func session(_ gemma: Gemma, hearing text: String, into inserter: Inserter, keeping kept: Kept = Kept()) -> DictationSession {
        let cleanup = Cleanup(words: WordList(own: [], builtIn: WordPack.words(in: Set(WordPack.all.filter(\.startsOn).map(\.id)))))
        return DictationSession(recorder: Quiet(), tinyASR: Heard(text: text), large: [:], inserter: inserter) {
            DictationOptions(listener: .tinyASR, language: .automatic, cleanup: cleanup, translator: Direct(gemma: gemma, kept: kept))
        }
    }

    private static func servers() throws -> [String] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/ps")
        process.arguments = ["-axo", "pid=,rss=,command="]
        process.standardOutput = pipe
        try process.run()
        let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
        let model = try #require(settings["EHKI_GEMMA"])
        return String(decoding: output, as: UTF8.self).split(separator: "\n").map(String.init).filter { $0.contains("llama-server") && $0.contains(model) }
    }

    private func waitUntilGone() async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while try !Self.servers().isEmpty, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(try Self.servers().isEmpty)
    }

    @Test(.enabled(if: settings["EHKI_LINES"] != nil)) func translatesTheStudysLines() async throws {
        let gemma = try Self.gemma()
        let output = URL(filePath: try #require(settings["EHKI_WRITE_TO"]))
        let start = ContinuousClock.now
        try await gemma.server.use { _ in }
        print("LOAD", (ContinuousClock.now - start) / .seconds(1), "busy", try busy())
        let warm = ContinuousClock.now
        await gemma.prepare()
        print("WARM", (ContinuousClock.now - warm) / .seconds(1), "MEMORY", try Self.servers().map { $0.prefix(20) })
        for file in try #require(settings["EHKI_LINES"]).split(separator: ":") {
            let lines = try JSONDecoder().decode([Line].self, from: Data(contentsOf: URL(filePath: String(file))))
            var results: [Result] = []
            for line in lines {
                let inserter = Inserter()
                let kept = Kept()
                let session = session(gemma, hearing: line.text, into: inserter, keeping: kept)
                session.begin()
                let released = ContinuousClock.now
                session.finish()
                await session.waitUntilDone()
                results.append(Result(
                    id: line.id, spoken: kept.spoken ?? "", english: kept.english ?? "", written: inserter.texts.last ?? "",
                    problem: session.translationProblem?.rawValue, seconds: (ContinuousClock.now - released) / .seconds(1)
                ))
            }
            try JSONEncoder().encode(results).write(to: output.appending(path: "swift-" + URL(filePath: String(file)).lastPathComponent))
        }
        print("MEMORY", try Self.servers().map { $0.prefix(20) }, "busy", try busy())
        await gemma.stop()
        try await waitUntilGone()
    }

    private func lines(_ files: String...) throws -> [String] {
        try files.flatMap { file in
            try JSONDecoder().decode([Line].self, from: Data(contentsOf: Self.root.appending(path: "tools/translation-check/\(file).json"))).map(\.text)
        }
    }

    @Test(.enabled(if: settings["EHKI_LONG"] != nil)) func translatesALongDictation() async throws {
        let gemma = try Self.gemma()
        await gemma.prepare()
        for text in [try lines("lines"), try lines("lines", "digits", "digits-second")].map({ $0.joined(separator: ". ") }) {
            let inserter = Inserter()
            let kept = Kept()
            let session = session(gemma, hearing: text, into: inserter, keeping: kept)
            session.begin()
            let released = ContinuousClock.now
            session.finish()
            await session.waitUntilDone()
            print(
                "LONG characters", text.count, "words", text.split(separator: " ").count, "allowed", TranslationText.allowance(for: text) + gemma.extraTime(for: text),
                "took", (ContinuousClock.now - released) / .seconds(1), "problem", session.translationProblem as Any, "busy", try busy()
            )
            print("LONG END", kept.english?.suffix(160) ?? "")
        }
        await gemma.stop()
        try await waitUntilGone()
    }

    @Test(.enabled(if: settings["EHKI_LIFE"] != nil)) func stopsWhenItShould() async throws {
        let gemma = try Self.gemma(idleLimit: .seconds(3))
        let inserter = Inserter()
        let first = session(gemma, hearing: "ابعتلي الملف النهارده", into: inserter)
        first.begin()
        first.finish()
        while !first.isTranslating { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(300))
        let pressed = ContinuousClock.now
        first.cancel(offeringUndo: true)
        #expect(first.phase == .finished(.cancelled))
        await first.waitUntilDone()
        print("ESC WHILE LOADING", (ContinuousClock.now - pressed) / .seconds(1), "servers", try Self.servers().count)
        #expect(inserter.texts.isEmpty)
        first.undo()
        await first.waitUntilDone()
        print("UNDO", inserter.texts)
        #expect(inserter.texts.count == 1)

        let long = try session(gemma, hearing: lines("lines").joined(separator: ". "), into: inserter)
        long.begin()
        long.finish()
        while !long.isTranslating { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .seconds(2))
        long.cancel(offeringUndo: true)
        await long.waitUntilDone()
        let next = session(gemma, hearing: "ابعتلي الملف النهارده", into: inserter)
        next.begin()
        let released = ContinuousClock.now
        next.finish()
        await next.waitUntilDone()
        print("AFTER ESC WHILE TRANSLATING", (ContinuousClock.now - released) / .seconds(1), inserter.texts)
        #expect(inserter.texts.count == 2)

        let idle = ContinuousClock.now
        try await waitUntilGone()
        print("UNLOADED AFTER", (ContinuousClock.now - idle) / .seconds(1))

        let loading = Task { await gemma.prepare() }
        while try Self.servers().isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(500))
        let quit = ContinuousClock.now
        await gemma.stop()
        try await waitUntilGone()
        await loading.value
        print("STOPPED WHILE LOADING", (ContinuousClock.now - quit) / .seconds(1))
    }

    @Test(.enabled(if: settings["EHKI_HOLD"] != nil)) func holdsTheServerUntilKilled() async throws {
        let gemma = try Self.gemma()
        await gemma.prepare()
        print("HOLDING", ProcessInfo.processInfo.processIdentifier)
        fflush(stdout)
        try await Task.sleep(for: .seconds(60))
        await gemma.stop()
    }

    @Test(.enabled(if: settings["EHKI_CLIP"] != nil)) func besideTheListener() async throws {
        let gemma = try Self.gemma()
        let source = AudioFileSource(URL(filePath: try #require(settings["EHKI_CLIP"])))
        let samples = try source.samples(in: 0..<source.sampleCount)
        let tiny = TinyASREngine(models: Self.root.appending(path: "Vendor/tinyasr/models"))
        try await tiny.prepare()
        let cohere = CohereDictation(helper: ListenerHelper(
            executable: Self.root.appending(path: ".build/debug/EhkiListener"),
            voiceModel: Self.root.appending(path: "Vendor/transcribe/silero-vad-v6.2-F32.gguf"), speechModel: URL(filePath: try #require(settings["EHKI_COHERE"]))
        ))
        let inserter = Inserter()
        for translates in [true, false] {
            let session = DictationSession(recorder: Clip(samples: samples), tinyASR: tiny, large: [.cohere: cohere], inserter: inserter) {
                DictationOptions(
                    listener: .cohere, language: .automatic, cleanup: Cleanup(words: WordList(own: [])),
                    translator: translates ? Direct(gemma: gemma, kept: Kept()) : nil
                )
            }
            for turn in 0..<5 {
                session.begin()
                try await Task.sleep(for: turn == 0 ? .seconds(Double(samples.count) / Double(Audio.sampleRate)) : .milliseconds(300))
                let released = ContinuousClock.now
                session.finish()
                await session.waitUntilDone()
                print("BESIDE", translates ? "english" : "as spoken", turn, (ContinuousClock.now - released) / .seconds(1), session.phase,
                      session.translationProblem as Any, inserter.texts.last ?? "")
            }
        }
        print("BESIDE seconds", Double(samples.count) / Double(Audio.sampleRate), "busy", try busy(), try Self.servers().map { $0.prefix(20) })
        await gemma.stop()
        await cohere.helper.stop()
        try await waitUntilGone()
    }

    private func busy() throws -> Double {
        var loads = [0.0]
        return getloadavg(&loads, 1) == 1 ? loads[0] : -1
    }
}

@MainActor
private final class Kept {
    var spoken: String?
    var english: String?
}

private struct Direct: Translating {
    let gemma: Gemma
    let kept: Kept

    func extraTime(for text: String) -> Duration { gemma.extraTime(for: text) }
    func prepare() async { await gemma.prepare() }

    func translate(_ text: String) async throws -> String {
        let english = try await gemma.answer(to: text)
        await MainActor.run { (kept.spoken, kept.english) = (text, english) }
        guard TranslationText.keepsNumbers(of: text, in: english) else { throw TranslationProblem.missingNumber }
        return english
    }
}

private actor Quiet: Recording {
    func start() {}
    func stop() -> [Float] { [0.1] }
}

private actor Clip: Recording {
    let samples: [Float]
    init(samples: [Float]) { self.samples = samples }
    func start() {}
    func stop() -> [Float] { samples }
}

private struct Heard: SpeechEngine {
    let text: String
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { text }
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
