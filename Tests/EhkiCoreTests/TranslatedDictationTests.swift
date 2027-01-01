import EhkiCore
import Testing

private actor Recorder: Recording {
    func start() {}
    func stop() -> [Float] { [0.1] }
}

private struct Engine: SpeechEngine {
    let text: String
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { text }
}

private actor Translator: Translating {
    private let answer: Result<String, any Error>
    private let delay: Duration
    private(set) var texts: [String] = []
    private(set) var prepares = 0
    private(set) var wasCancelled = false
    private let extra: Duration
    init(_ answer: String, delay: Duration = .zero, extraTime: Duration = .zero) {
        self.answer = .success(answer)
        extra = extraTime
        self.delay = delay
    }
    init(failing problem: any Error) {
        answer = .failure(problem)
        extra = .zero
        delay = .zero
    }
    nonisolated func extraTime(for _: String) -> Duration { extra }
    func prepare() { prepares += 1 }
    func translate(_ text: String) async throws -> String {
        texts.append(text)
        do { try await Task.sleep(for: delay) } catch {
            wasCancelled = true
            throw error
        }
        return try answer.get()
    }
}

@MainActor
private final class Inserter: Inserting {
    var texts: [String] = []
    var result = InsertionResult.inserted
    var startsPrivate = false
    var isPrivateNow = false
    var lastPlace: TypingPlace { TypingPlace(appName: "Notes", isPrivate: startsPrivate) }
    func rememberTarget() {}
    func isInPrivatePlace() -> Bool { isPrivateNow }
    func insert(_ text: String) -> InsertionResult {
        texts.append(text)
        return result
    }
}

private struct Strange: Error {}

@MainActor
final class TranslatedDictationTests {
    private let inserter = Inserter()
    private var translator: Translator?
    private var written: [WrittenDictation] = []
    private let question = "إيه عاصمة فرنسا؟"

    private func session(_ translator: Translator, hearing text: String? = nil, limit: Duration = .seconds(20)) -> DictationSession {
        self.translator = translator
        let session = DictationSession(
            recorder: Recorder(), tinyASR: Engine(text: text ?? question), large: [:], inserter: inserter, translationLimit: { _ in limit }
        ) { [unowned self] in
            DictationOptions(listener: .tinyASR, language: .automatic, cleanup: Cleanup(words: WordList(own: [])), translator: self.translator)
        }
        session.onWrite = { [unowned self] in written.append($0) }
        return session
    }

    private func dictate(_ session: DictationSession) async {
        session.begin()
        session.finish()
        await session.waitUntilDone()
    }

    private func untilTranslating(_ session: DictationSession, _ translator: Translator) async {
        while await translator.texts.isEmpty { await Task.yield() }
        #expect(session.isTranslating)
    }

    @Test func theEnglishIsWrittenAndBothAreKept() async {
        let translator = Translator("What is the capital of France?\n")
        let session = session(translator)
        await dictate(session)
        #expect(await translator.texts == [question])
        #expect(inserter.texts == ["What is the capital of France?"])
        #expect(written.map(\.text) == ["What is the capital of France?"])
        #expect(written.map(\.spoken) == [question])
        #expect(written.map(\.heard) == [question])
        #expect(session.lastText == "What is the capital of France?")
        #expect(session.translationProblem == nil)
        #expect(!session.isTranslating)
        #expect(await translator.prepares == 1)
    }

    @Test(arguments: TranslationProblem.allCases)
    func aProblemWritesWhatWasSaidOnce(problem: TranslationProblem) async {
        let session = session(Translator(failing: problem))
        await dictate(session)
        #expect(inserter.texts == [question])
        #expect(session.translationProblem == problem)
        #expect(session.phase == .finished(.written(.inserted, usedBackup: false)))
        #expect(written.map(\.text) == [question])
        #expect(written.map(\.spoken) == [nil])
    }

    @Test(arguments: ["", " \n", String(repeating: "A very long poem. ", count: 40)])
    func anAnswerThatIsNotATranslationIsNotWritten(answer: String) async {
        let session = session(Translator(answer))
        await dictate(session)
        #expect(inserter.texts == [question])
        #expect(session.translationProblem == .failed)
    }

    @Test func anUnknownErrorStillWrites() async {
        let session = session(Translator(failing: Strange()))
        await dictate(session)
        #expect(inserter.texts == [question])
        #expect(session.translationProblem == .failed)
    }

    @Test func aSlowTranslationIsLeftBehind() async throws {
        let translator = Translator("late", delay: .milliseconds(150))
        let session = session(translator, limit: .milliseconds(30))
        await dictate(session)
        #expect(inserter.texts == [question])
        #expect(session.translationProblem == .tooSlow)
        try await Task.sleep(for: .milliseconds(250))
        #expect(inserter.texts == [question])
        #expect(await translator.wasCancelled)
    }

    @Test func aTranslatorThatStartsSlowlyGetsItsExtraTime() async {
        let session = session(Translator("In English", delay: .milliseconds(150), extraTime: .seconds(20)), limit: .milliseconds(30))
        await dictate(session)
        #expect(inserter.texts == ["In English"])
        #expect(session.translationProblem == nil)
    }

    @Test func escStopsTheTranslationAndUndoBringsItBack() async {
        let slow = Translator("late", delay: .seconds(30))
        let session = session(slow)
        session.begin()
        session.finish()
        await untilTranslating(session, slow)
        session.cancel(offeringUndo: true)
        await session.waitUntilDone()
        #expect(session.phase == .finished(.cancelled))
        #expect(inserter.texts.isEmpty)
        while await !slow.wasCancelled { await Task.yield() }
        translator = Translator("English")
        session.undo()
        await session.waitUntilDone()
        #expect(inserter.texts == ["English"])
    }

    @Test func turningItOffBeforeTheTextIsReadySendsNothing() async {
        let translator = Translator("English")
        let session = session(translator)
        session.begin()
        self.translator = nil
        session.finish()
        await session.waitUntilDone()
        #expect(inserter.texts == [question])
        #expect(await translator.texts.isEmpty)
        #expect(session.translationProblem == nil)
    }

    @Test(arguments: [true, false])
    func passwordFieldsAreNeverSent(fromTheStart: Bool) async {
        let translator = Translator("English")
        let session = session(translator)
        inserter.startsPrivate = fromTheStart
        inserter.isPrivateNow = !fromTheStart
        await dictate(session)
        #expect(await translator.texts.isEmpty)
        #expect(session.translationProblem == .passwordField)
        #expect(inserter.texts == [question])
        #expect(written.isEmpty == fromTheStart)
    }

    @Test(arguments: ["Can you check the PR?", "42"])
    func englishIsNotSent(text: String) async {
        let translator = Translator("something else")
        let session = session(translator, hearing: text)
        await dictate(session)
        #expect(await translator.texts.isEmpty)
        #expect(inserter.texts == [text])
        #expect(session.translationProblem == nil)
    }

    @Test func quittingWritesAsSpokenWithoutWaiting() async {
        let translator = Translator("late", delay: .seconds(30))
        let session = session(translator)
        session.begin()
        session.finish()
        await untilTranslating(session, translator)
        session.finishWithoutTranslating()
        await session.waitUntilDone()
        #expect(inserter.texts == [question])
    }

    @Test func retryAfterAProblemOffersTheEnglishWithoutWritingTwice() async {
        let session = session(Translator(failing: TranslationProblem.offline))
        await dictate(session)
        translator = Translator("English")
        session.retry()
        await session.waitUntilDone()
        #expect(inserter.texts == [question])
        #expect(session.lastText == "English")
        #expect(session.translationProblem == nil)
    }

    @Test func aProblemDoesNotStayForTheNextDictation() async {
        let session = session(Translator(failing: TranslationProblem.offline))
        await dictate(session)
        session.begin()
        #expect(session.translationProblem == nil)
        session.cancel()
    }

    @Test func hiddenCharactersAreRemovedFromAnAnswer() {
        #expect(TranslationText.accepted("one\u{1B}[2J\u{8}\ntwo\r\n", for: "واحد") == "one[2J\ntwo")
        #expect(TranslationText.allowance(for: "") == .seconds(10))
        #expect(TranslationText.allowance(for: String(repeating: "ا", count: 1000)) == .seconds(15))
    }
}
