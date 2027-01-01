import EhkiCore
import Testing

struct CleanupTests {
    private let cleanup = Cleanup(words: WordList(own: [], builtIn: BuiltInWords.developer))

    @Test(arguments: [
        ("البيلد بتاع البيت رايس واقع، ابعت لي لينك اللوج كده على سلاك.", "الـ build بتاع الـ Bitrise واقع، ابعت لي link الـ log كده على Slack."),
        ("متعملش ميرج للبي ار دلوقتي، استنى لما التستات تعدي.", "متعملش merge للـ PR دلوقتي، استنى لما الـ tests تعدي."),
        ("خلينا نأجل الميتينج لبكرة الساعة 5 ونص علشان التيم يلحق يراجع.", "خلينا نأجل الـ meeting لبكرة الساعة 5 ونص علشان الـ team يلحق يراجع."),
        ("إيه عاصمة فرنسا وممكن تكتبلي كود بايثون؟", "إيه عاصمة فرنسا وممكن تكتبلي code Python؟"),
        ("أنا رايح السوق بكرة الصبح أجيب خضار وفاكهة.", "أنا رايح السوق بكرة الصبح أجيب خضار وفاكهة."),
        ("مش أنا اللي مسحت الفايل، هو اللي مسحه.", "مش أنا اللي مسحت الـ file، هو اللي مسحه."),
        ("عايزك تعملي الفاكتور للكود، وتحط النتورك في سيرفس لوحدها.", "عايزك تعملي الفاكتور للـ code، وتحط الـ network في service لوحدها."),
    ])
    func tinyASRTranscripts(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("البيلد بتاع الbitrise واقع ابعتلي link اللوج كده على slack", "الـ build بتاع الـ Bitrise واقع ابعتلي link الـ log كده على Slack"),
        ("خلينا أجي للميتنج لبكرة الساعة 5:30 عشان ال team يلحق يراجع", "خلينا أجي للـ meeting لبكرة الساعة 5:30 عشان الـ team يلحق يراجع"),
        ("عايزك تعمل لي factor للcode وتحط الnetwork في service لوحدها", "عايزك تعمل لي factor للـ code وتحط الـ network في service لوحدها"),
    ])
    func qwenCleoTranscripts(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("والبيلد خلص", "والـ build خلص"),
        ("وميرج كمان", "و merge كمان"),
        ("بالكود ده", "بالـ code ده"),
        ("ابعته لسلاك", "ابعته لـ Slack"),
    ])
    func prefixesStay(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        "بلد جميلة والكودية بعيدة", "الأمم المتحدة", "قابلت تيم حسن", "لا لا مش كده", "شوية شوية",
        "الحد، لأ، التلات", "يعني إيه الكلام ده؟", "cut me some slack", "I had had enough",
    ])
    func ordinaryWordsAreUntouched(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test(arguments: [
        "add it to the .gitignore file", "حط الملف في .env وشغله", ".NET حلوة", ".gitignore is missing", "it costs .5 dollars",
    ])
    func namesThatStartWithADotStay(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test(arguments: [
        ("تمام . ماشي", "تمام. ماشي"), ("خلاص .", "خلاص."), ("wait ...hello", "wait...hello"), ("...hello", "hello"), (". تمام", "تمام"),
        ("تمام .بكرة", "تمام.بكرة"), ("Um, .NET is fine", ".NET is fine"),
    ])
    func strayDotsAreTidied(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: ["افتح LoginView.swift وشوفه", "ادخل على swift.org", "شوف src/swift/main"])
    func namesInsideFilesAndAddressesStay(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test func fillersAndStuttersGo() {
        #expect(cleanup.clean("اممم، أنا أنا رايح في في السوق") == "أنا رايح في السوق")
        #expect(cleanup.clean("Um, the the meeting is, uh, late") == "the meeting is, late")
        #expect(cleanup.clean("اممم").isEmpty)
    }

    @Test func ownWordsWinOverBuiltInOnes() {
        let own = Cleanup(words: WordList(own: [Word(written: "Merge Team", heard: ["ميرج"])], builtIn: BuiltInWords.developer))
        #expect(own.clean("كلم ميرج") == "كلم Merge Team")
    }

    @Test func anArabicReplacementJoinsItsPrefix() {
        let own = Cleanup(words: WordList(own: [Word(written: "عبيدة", heard: ["عبيده", "عوبيدا"])]))
        #expect(own.clean("قول لعوبيدا وعبيده") == "قول لعبيدة وعبيدة")
    }

    @Test func emptyAndStrangeEntriesAreIgnored() {
        let own = Cleanup(words: WordList(own: [Word(written: " ", heard: ["كلام"]), Word(written: "C++ (new)", heard: ["سي بلس بلس", ""])]))
        #expect(own.clean("كلام عن سي بلس بلس") == "كلام عن C++ (new)")
    }
}
