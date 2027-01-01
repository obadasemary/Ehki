import Foundation
import EhkiCore
@testable import EhkiEngines
import Testing

@Suite(.serialized)
struct QwenCleoEngineTests {
    private static let models = URL.applicationSupportDirectory.appending(path: "Ehki/Models/QwenCleo")
    private static let canRun = Fixtures.hasRecordings && FileManager.default.fileExists(atPath: models.appending(path: "qwencleo-asr-q8_0.gguf").path)

    private func engine(idleLimit: Duration = .seconds(60)) -> QwenCleoEngine {
        QwenCleoEngine(
            executable: Fixtures.root.appending(path: "Vendor/llama/llama-server"),
            model: Self.models.appending(path: "qwencleo-asr-q8_0.gguf"),
            projector: Self.models.appending(path: "mmproj-qwencleo-asr-f16.gguf"),
            idleLimit: idleLimit
        )
    }

    @Test(.enabled(if: canRun)) func hearsTheRecordings() async throws {
        let engine = engine()
        let first = try await engine.transcribe(Fixtures.samples("01"), language: .automatic)
        #expect(first == "البيلد بتاع الbitrise واقع ابعتلي link اللوج كده على slack")
        let fourth = try await engine.transcribe(Fixtures.samples("04"), language: .automatic)
        #expect(fourth == "ايه عاصمة فرنسا وممكن تكتبلي code python")
        await engine.server.stop()
    }

    @Test(.enabled(if: canRun)) func aLongDictationKeepsItsEnd() async throws {
        var long: [Float] = []
        for _ in 0..<2 {
            for name in ["05", "01", "04", "05", "07", "02"] { long += try Fixtures.samples(name) }
        }
        #expect(long.count > Audio.sampleRate * 75)
        let engine = engine()
        let text = try await engine.transcribe(long, language: .automatic)
        #expect(text.components(separatedBy: "فرنسا").count == 3)
        #expect(text.components(separatedBy: "لوحدها").count == 3)
        #expect(text.hasSuffix("تعدي"))
        await engine.server.stop()
    }

    @Test(.enabled(if: canRun)) func stopsWhenIdle() async throws {
        let engine = engine(idleLimit: .seconds(3))
        try await engine.prepare()
        #expect(await engine.server.isRunning)
        try await Task.sleep(for: .seconds(4))
        #expect(await !engine.server.isRunning)
    }

    @Test func aMissingModelIsAnError() async {
        let engine = QwenCleoEngine(executable: URL(filePath: "/bin/echo"), model: URL(filePath: "/no"), projector: URL(filePath: "/no"))
        await #expect(throws: EngineError.modelMissing) { try await engine.prepare() }
    }

    @Test func aHelperThatQuitsIsAnError() async {
        let server = LlamaServer(executable: URL(filePath: "/usr/bin/false"), arguments: [])
        await #expect(throws: EngineError.serverStopped) { try await server.use { _ in } }
    }

    @Test func cutsLongAudioInQuietPlaces() {
        var samples = [Float](repeating: 0.5, count: Audio.sampleRate * 70)
        let pause = Audio.sampleRate * 25
        for index in pause..<pause + Audio.sampleRate { samples[index] = 0 }
        let pieces = QwenCleoEngine.pieces(of: samples)
        #expect(pieces.reduce(0) { $0 + $1.count } == samples.count)
        #expect(pieces.allSatisfy { $0.count <= Audio.sampleRate * 30 })
        #expect((pause...pause + Audio.sampleRate).contains(pieces[0].endIndex))
        #expect(QwenCleoEngine.pieces(of: []).isEmpty)
    }

    @Test func readsTheAnswer() {
        #expect(QwenCleoEngine.text(from: "language Arabic<asr_text>اهلا ") == "اهلا")
        #expect(QwenCleoEngine.text(from: "hello") == "hello")
    }
}
