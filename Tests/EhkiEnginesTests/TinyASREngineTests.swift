import EhkiCore
import EhkiEngines
import Testing

struct TinyASREngineTests {
    private let engine = TinyASREngine(models: Fixtures.tinyASRModels)

    @Test(.enabled(if: Fixtures.hasRecordings), arguments: [
        ("01", "البيلد بتاع البيت رايس واقع، ابعت لي لينك اللوج كده على سلاك."),
        ("02", "متعملش ميرج للبي ار دلوقتي، استنى لما التستات تعدي."),
        ("03", "خلينا نأجل الميتينج لبكرة الساعة 5 ونص علشان التيم يلحق يراجع."),
        ("04", "إيه عاصمة فرنسا وممكن تكتبلي كود بايثون؟"),
        ("05", "أنا رايح السوق بكرة الصبح أجيب خضار وفاكهة."),
        ("06", "مش أنا اللي مسحت الفايل، هو اللي مسحه."),
        ("07", "عايزك تعملي الفاكتور للكود، وتحط النيتورك في سيرفس لوحدها."),
    ])
    func matchesTheReferenceHelper(name: String, text: String) async throws {
        let samples = try Fixtures.samples(name)
        #expect(try await engine.transcribe(samples, language: .arabic) == text)
        #expect(try await engine.transcribe(samples, language: .automatic) == text)
    }

    @Test(.enabled(if: Fixtures.hasRecordings), arguments: [3.3, 15, 40])
    func speechAfterAPauseIsKept(seconds: Double) async throws {
        let pause = [Float](repeating: 0, count: Int(Double(Audio.sampleRate) * seconds))
        let samples = try pause + Fixtures.samples("04") + pause + Fixtures.samples("05") + pause + Fixtures.samples("06")
        let text = try await engine.transcribe(samples, language: .arabic)
        for word in ["عاصمة", "بايثون", "رايح", "وفاكهة", "الفايل", "مسحه"] { #expect(text.contains(word)) }
    }

    @Test(.enabled(if: Fixtures.hasRecordings), arguments: [Float.nan, .infinity, -1e30])
    func brokenSamplesDoNotStopIt(value: Float) async throws {
        var samples = try Fixtures.samples("05")
        for index in 0..<Audio.sampleRate / 4 { samples[index] = value }
        #expect(try await engine.transcribe(samples, language: .automatic).contains("وفاكهة"))
    }

    @Test func silenceIsEmpty() async throws {
        let silence = [Float](repeating: 0, count: Audio.sampleRate * 3)
        #expect(try await engine.transcribe(silence, language: .automatic).isEmpty)
        #expect(try await engine.transcribe(silence, language: .arabic).isEmpty)
        #expect(try await engine.transcribe([], language: .automatic).isEmpty)
    }

    @Test func missingModelsAreAnError() async {
        let broken = TinyASREngine(models: Fixtures.root.appending(path: "nowhere"))
        await #expect(throws: (any Error).self) { try await broken.prepare() }
    }
}
