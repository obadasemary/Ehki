import EhkiCore
@testable import EhkiEngines
import EhkiTranscriber
import Foundation
import Synchronization
import Testing

struct CohereInAppTests {
    private static let file = URL(filePath: "/usr/bin/true")
    private let samples = [Float](repeating: 0.1, count: 16)

    private func wait(until done: () async -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(30)
        while await !done(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(5)) }
        #expect(await done())
    }

    @Test func itLoadsOnceWarmsUpAndWrites() async throws {
        let models = Models()
        let cohere = CohereInApp(file: Self.file, load: models.load)
        try await cohere.prepare()
        #expect(try await cohere.transcribe(samples, language: .arabic) == "راجع الـ pull request.")
        #expect(try await cohere.transcribe([], language: .arabic) == "")
        #expect(models.log == ["load", "warm", "arabic"])
    }

    @Test func otherAlphabetsAreHeardAgainInArabicAsOnTheMac() async throws {
        let models = Models(answers: ["ありがとう", "شكرا"])
        let cohere = CohereInApp(file: Self.file, load: models.load)
        #expect(try await cohere.transcribe(samples, language: .automatic) == "شكرا")
        #expect(models.log == ["load", "warm", "automatic", "arabic"])
    }

    @Test func aLongRecordingIsCutIntoPieces() async throws {
        let models = Models(answers: ["one", "two", "three"])
        let long = [Float](repeating: 0.1, count: Audio.sampleRate * 65)
        #expect(try await CohereInApp(file: Self.file, load: models.load).transcribe(long, language: .english) == "one two three")
        #expect(models.longest <= Audio.sampleRate * 30)
    }

    @Test func aBrokenModelIsLoadedAgainOnce() async throws {
        let models = Models(answers: [nil, "تمام"])
        let cohere = CohereInApp(file: Self.file, load: models.load)
        #expect(try await cohere.transcribe(samples, language: .arabic) == "تمام")
        #expect(models.log == ["load", "warm", "arabic", "free", "load", "warm", "arabic"])
        let hopeless = Models(answers: [nil, nil, nil])
        await #expect(throws: EngineError.serverStopped) {
            try await CohereInApp(file: Self.file, load: hopeless.load).transcribe(samples, language: .arabic)
        }
        #expect(hopeless.log.count { $0 == "load" } == 2)
    }

    @Test func nothingRunsWhileEhkiIsAway() async throws {
        let models = Models()
        let cohere = CohereInApp(file: Self.file, load: models.load)
        cohere.leaveFront()
        await #expect(throws: EngineError.serverStopped) { try await cohere.prepare() }
        await #expect(throws: EngineError.serverStopped) { try await cohere.transcribe(samples, language: .arabic) }
        #expect(models.log.isEmpty)
        cohere.comeToFront()
        #expect(try await cohere.transcribe(samples, language: .arabic) == "راجع الـ pull request.")
    }

    @Test func leavingStopsTheWorkFreesTheModelAndComingBackLoadsItAgain() async throws {
        let models = Models(waits: true)
        let cohere = CohereInApp(file: Self.file, load: models.load)
        let writing = Task { try await cohere.transcribe(samples, language: .arabic) }
        try await wait { models.log.contains("arabic") }
        cohere.leaveFront()
        await cohere.release()
        await #expect(throws: EngineError.serverStopped) { try await writing.value }
        #expect(await !cohere.isLoaded)
        #expect(models.log == ["load", "warm", "arabic", "free"])
        cohere.comeToFront()
        models.stopWaiting()
        #expect(try await cohere.transcribe(samples, language: .arabic) == "راجع الـ pull request.")
    }

    @Test func aQuickTripAwayStartsThePieceAgain() async throws {
        let models = Models(waits: true)
        let cohere = CohereInApp(file: Self.file, load: models.load)
        let writing = Task { try await cohere.transcribe(samples, language: .arabic) }
        try await wait { models.log.contains("arabic") }
        models.stopWaiting()
        cohere.leaveFront()
        cohere.comeToFront()
        #expect(try await writing.value == "راجع الـ pull request.")
        #expect(models.log == ["load", "warm", "arabic", "free", "load", "warm", "arabic"])
    }

    @Test func cancellingStopsTheWorkAndKeepsTheModel() async throws {
        let models = Models(waits: true)
        let cohere = CohereInApp(file: Self.file, load: models.load)
        let writing = Task { try await cohere.transcribe(samples, language: .arabic) }
        try await wait { models.log.contains("arabic") }
        writing.cancel()
        await #expect(throws: CancellationError.self) { try await writing.value }
        #expect(await cohere.isLoaded)
    }

    @Test func memoryIsGivenBackAtOnceWhenIdleAndAfterTheWorkWhenBusy() async throws {
        let models = Models(waits: true)
        let cohere = CohereInApp(file: Self.file, load: models.load)
        try await cohere.prepare()
        await cohere.releaseWhenUnused()
        #expect(models.log == ["load", "warm", "free"])
        try await cohere.keepRunning {
            try await cohere.prepare()
            await cohere.releaseWhenUnused()
            #expect(await cohere.isLoaded)
        }
        #expect(await !cohere.isLoaded)
    }

    @Test func itIsFreedWhenItWaitsTooLongAndBeforeExit() async throws {
        let models = Models(waits: true)
        let idle = CohereInApp(file: Self.file, idleLimit: .milliseconds(30), load: models.load)
        try await idle.prepare()
        try await wait { await !idle.isLoaded }
        let cohere = CohereInApp(file: Self.file, load: models.load)
        let writing = Task { try await cohere.transcribe(samples, language: .arabic) }
        try await wait { models.log.contains("arabic") }
        cohere.releaseBeforeExit()
        #expect(models.log.last == "free")
        await #expect(throws: EngineError.serverStopped) { try await writing.value }
    }

    @Test func aMissingFileAndAFileThatIsNotAModelAreErrors() async {
        let models = Models()
        await #expect(throws: EngineError.modelMissing) { try await CohereInApp(file: URL(filePath: "/no"), load: models.load).prepare() }
        await #expect(throws: EngineError.cannotLoad("true")) {
            try await CohereInApp(file: Self.file) { SpeechModel(path: $0.path, on: .graphicsOnly) }.prepare()
        }
    }

    @Test func onlyTabletsLikeTheTestedOneAreOfferedCohere() {
        func can(_ isPad: Bool, _ hasTestedGraphics: Bool, _ gigabytes: Double) -> Bool {
            CohereSupport.canRun(isPad: isPad, hasTestedGraphics: hasTestedGraphics, memory: UInt64(gigabytes * 1_073_741_824))
        }
        #expect(can(true, true, 7.4) && can(true, true, 16))
        #expect(!can(false, true, 8) && !can(true, false, 8) && !can(true, true, 6))
    }

    private static let realModel = ProcessInfo.processInfo.environment["EHKI_COHERE"].map { URL(filePath: $0) }

    @Test(.enabled(if: realModel != nil && ProcessInfo.processInfo.environment["EHKI_CLIP"] != nil))
    func theRealModelWritesTheSameHereAsInTheMacsHelper() async throws {
        let model = try #require(Self.realModel)
        let sound = AudioFileSource(URL(filePath: try #require(ProcessInfo.processInfo.environment["EHKI_CLIP"])))
        let samples = try sound.samples(in: 0..<sound.sampleCount)
        let here = CohereInApp(file: model) { SpeechModel(path: $0.path, on: .graphicsOnly) }
        let mac = CohereDictation(helper: Fixtures.listener(speechModel: model))
        let mine = try await here.transcribe(samples, language: .arabic)
        #expect(!mine.isEmpty)
        #expect(try await mac.transcribe(samples, language: .arabic) == mine)
        here.releaseBeforeExit()
        await mac.helper.stop()
    }
}

private final class Models: Sendable {
    private struct Inside {
        var log: [String] = []
        var answers: [String?]
        var waits: Bool
        var longest = 0
    }

    private let inside: Mutex<Inside>

    init(answers: [String?] = [], waits: Bool = false) { inside = Mutex(Inside(answers: answers, waits: waits)) }

    var log: [String] { inside.withLock { $0.log } }
    var longest: Int { inside.withLock { $0.longest } }
    func stopWaiting() { inside.withLock { $0.waits = false } }

    @Sendable func load(_: URL) -> (any SpeechModeling)? {
        note("load")
        return Model(self)
    }

    private func note(_ word: String) { inside.withLock { $0.log.append(word) } }

    private final class Model: SpeechModeling {
        private let models: Models
        init(_ models: Models) { self.models = models }
        deinit { models.note("free") }

        func warmUp() { models.note("warm") }

        func hear(_ samples: [Float], language: SpokenLanguage, shouldStop: @escaping @Sendable () -> Bool) -> HeardSpeech? {
            let (waits, answer) = models.inside.withLock { inside in
                inside.log.append(language.rawValue)
                inside.longest = max(inside.longest, samples.count)
                return (inside.waits, inside.answers.isEmpty ? "راجع الـ pull request." : inside.answers.removeFirst())
            }
            while waits {
                if shouldStop() { return nil }
                Thread.sleep(forTimeInterval: 0.002)
            }
            return answer.map { HeardSpeech(text: $0, isComplete: true) }
        }
    }
}
