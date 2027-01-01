import EhkiCore
import Foundation
import Testing

struct WordFixTests {
    private func clean(_ heard: String, _ own: [Word]) -> String {
        Cleanup(words: WordList(own: own, builtIn: WordPack.words(in: [.developer, .work]))).clean(heard)
    }

    @Test(arguments: [
        ("هعمل ريستارت للنسخة الجديدة.", "ريستارت", "restart", "ريستارت", "هعمل restart للنسخة الجديدة."),
        ("محتاج نبص عليه في الستيجنج.", "الستيجنج", "staging", "ستيجنج", "محتاج نبص عليه في الـ staging."),
        ("ابعته للستيجنج؟", "للستيجنج", "staging", "ستيجنج", "ابعته للـ staging؟"),
        ("والتشيكاوت واقع", "والتشيكاوت", "checkout", "تشيكاوت", "والـ checkout واقع"),
        ("كلم عوبيدا، ضروري", "عوبيدا", "عبيدة", "عوبيدا", "كلم عبيدة، ضروري"),
        ("افتح الفاكتور", "الفاكتور", "الـ refactor", "فاكتور", "افتح الـ refactor"),
        ("the factor is done", "factor", "refactor", "factor", "the refactor is done"),
    ])
    func aFixedWordComesOutRightNextTime(heard: String, wrong: String, right: String, spelling: String, fixed: String) throws {
        let fix = WordFix(text: clean(heard, []), heard: heard)
        let index = try #require(fix.tokens.first { $0.text == wrong }?.id)
        #expect(fix.heardAs(index...index, correction: right) == spelling)
        #expect(fix.fixed(index...index, correction: right) == fixed)
        var words: [Word] = []
        words.remember(fix.written(right), heard: [fix.heardAs(index...index, correction: right)])
        #expect(clean(heard, words) == fixed)
    }

    @Test(arguments: [
        ("عايز الميرج بسرعة", "merge", "Merge Team", "ميرج"),
        ("ابعته لسلاك دلوقتي", "Slack", "slack", "سلاك"),
        ("وميرج كمان", "merge", "Murj", "ميرج"),
        ("البيلد بتاع البيت رايس واقع", "Bitrise", "Bit Rise", "بيت رايس"),
        ("بيلد ميرج كوميت", "merge", "marge", "ميرج"),
    ])
    func aWordEhkiAlreadyReplacedIsTracedToWhatWasHeard(heard: String, wrong: String, right: String, spelling: String) throws {
        let text = clean(heard, [])
        let fix = WordFix(text: text, heard: heard)
        let index = try #require(fix.tokens.first { $0.text == wrong }?.id)
        #expect(fix.heardAs(index...index, correction: right) == spelling)
        var words: [Word] = []
        words.remember(fix.written(right), heard: [spelling])
        #expect(clean(heard, words) == text.replacingOccurrences(of: wrong, with: right))
        #expect(fix.fixed(index...index, correction: right) == clean(heard, words))
    }

    @Test func severalWordsBecomeOne() {
        let heard = "كلم كوبر نيتس النهارده"
        let fix = WordFix(text: heard, heard: heard)
        #expect(fix.fixed(1...2, correction: "Kubernetes") == "كلم Kubernetes النهارده")
        #expect(fix.heardAs(1...2, correction: "Kubernetes") == "كوبر نيتس")
    }

    @Test func joinersAreNotWords() {
        let fix = WordFix(text: "الـ build واقع", heard: "البيلد واقع")
        #expect(fix.tokens.map(\.isJoiner) == [true, false, false])
    }

    @Test func aSecondSpellingJoinsTheSameWord() {
        var words = [Word(written: "deploy", heard: ["ديبلوي"]), Word(written: "Sara", heard: ["ساره", "دبلوي"])]
        let id = words[0].id
        words.remember("deploy", heard: ["دبلوي", "ديبلوى"])
        #expect(words.map(\.written) == ["deploy", "Sara"])
        #expect(words[0].heard == ["دبلوي", "ديبلوى"])
        #expect(words[0].id == id)
        #expect(words[1].heard == ["ساره"])
    }

    @Test func importAddsAndReplaces() throws {
        var words = [Word(written: "deploy", heard: ["ديبلوي"]), Word(written: "Figma", heard: ["فيجما"])]
        let file = try Word.encode([Word(written: "deploy", heard: ["دبلوي"]), Word(written: "staging", heard: ["ستيجنج"]),
                                    Word(written: "Figma", heard: ["فيجما"])])
        #expect(words.merge(try Word.decode(file)) == 2)
        #expect(words.map(\.written) == ["deploy", "staging", "Figma"])
        #expect(words[0].heard == ["ديبلوي", "دبلوي"])
        #expect(words.merge(try Word.decode(file)) == 0)
    }

    @Test func aHandWrittenFileNeedsNoIdentifiers() throws {
        let words = try Word.decode(Data(#"[{"written":"deploy","heard":["ديبلوي"]}]"#.utf8))
        #expect(words.map(\.written) == ["deploy"])
        #expect(throws: (any Error).self) { try Word.decode(Data("{}".utf8)) }
    }

    @Test(arguments: ["كلام", "الكلام", "فيل", "إجتماع", "وقت"])
    func ordinaryWordsAreNoticed(word: String) {
        #expect(OrdinaryWords.contains(word))
    }

    @Test(arguments: ["ستيجنج", "ديبلوي", "كود", "deploy", "بيت رايس"])
    func loanwordsAreNot(word: String) {
        #expect(!OrdinaryWords.contains(word, dictionary: { ["كود", "deploy"].contains($0) }))
    }

    @Test func theDictionaryIsAskedLast() {
        #expect(OrdinaryWords.contains("الخزنة", dictionary: { $0 == "خزنة" }))
    }

    @Test func packsNeverHoldOrdinaryWords() {
        for pack in WordPack.all {
            for spelling in pack.words.flatMap(\.heard) { #expect(!OrdinaryWords.contains(spelling), "\(spelling)") }
        }
    }

    @Test func packsAreIndependent() {
        #expect(WordPack.words(in: []).isEmpty)
        let design = Cleanup(words: WordList(own: [], builtIn: WordPack.words(in: [.design])))
        #expect(design.clean("كبر البادينج بعد الميرج") == "كبر الـ padding بعد الميرج")
    }

    @Test(arguments: [
        ("ابعتلي الـ screenshot", TextDirection.rightToLeft), ("merge الـ PR ده", .rightToLeft), ("Can you check?", .leftToRight),
        ("12:30", .leftToRight), ("The word ميرج means merge in our team", .leftToRight),
    ])
    func direction(text: String, direction: TextDirection) {
        #expect(TextDirection(of: text) == direction)
    }
}
