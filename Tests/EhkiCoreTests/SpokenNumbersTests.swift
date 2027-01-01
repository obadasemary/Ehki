import EhkiCore
import Testing

struct SpokenNumbersTests {
    private let cleanup = Cleanup(words: WordList(own: [], builtIn: BuiltInWords.developer))

    @Test(arguments: [
        ("امسح ثمانية عشر دوت ثلاثة دوت واحد", "امسح 18.3.1"),
        ("امسح ثمانية عشر نقطة ثلاثة نقطة واحد.", "امسح 18.3.1."),
        ("امسح تمنتاشر نقطة تلاتة نقطة واحد، وبعدين كمل", "امسح 18.3.1، وبعدين كمل"),
        ("نزل ستة وعشرين بوينت اتنين", "نزل 26.2"),
        ("نزل ستة و عشرين نقطة صفر", "نزل 26.0"),
        ("النسخة ثَلاثةٌ نقطة أربعة", "النسخة 3.4"),
        ("النسخة ١٨ نقطة ٣", "النسخة 18.3"),
        ("النسخة 18 دوت 3 دوت واحد", "النسخة 18.3.1"),
        ("النسخة 18.3 نقطة واحد", "النسخة 18.3.1"),
        ("حدث لتمنتاشر نقطة خمسة", "حدث لـ 18.5"),
        ("حدث ال18 نقطة 5", "حدث الـ 18.5"),
        ("سبعتاشر نقطة واحد وتمنتاشر نقطة اتنين", "17.1 و 18.2"),
        ("اتنا عشر نقطة احدى عشرة", "12.11"),
        ("مية اتنين وتسعين دوت مية تمانية وستين دوت واحد دوت خمسة", "192.168.1.5"),
        ("ثلاثمائة وخمسة نقطة اثنين", "305.2"),
        ("تلاتة نقطة خمسة مليون", "3.5 مليون"),
        ("امسح 18 نقطة 3 نقطة", "امسح 18.3 نقطة"),
        ("18 نقطة 3 وعشرة أيام", "18.3 وعشرة أيام"),
    ])
    func arabicVersions(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("Delete eighteen point three point one", "Delete 18.3.1"),
        ("Delete Eighteen dot three dot one.", "Delete 18.3.1."),
        ("iOS twenty-six point two is out", "iOS 26.2 is out"),
        ("iOS twenty six point zero", "iOS 26.0"),
        ("one point five million", "1.5 million"),
        ("امسح eighteen نقطة ثلاثة point one", "امسح 18.3.1"),
    ])
    func englishVersions(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        "واحد صاحبي قالي نقطة مهمة", "عندي خمسة نقطة ومن أول السطر", "نقطة واحد", "تلاتة وعشرين يوم", "خسرنا تلاتة نقطة واحدة",
        "تلاتة. نقطة اتنين", "ألف شكر", "ألف وخمسة نقطة تلاتة", "18 نقطة تلاتة واحد قالي", "خمسة تمنتاشر نقطة تلاتة",
        "at one point two people left", "I made one point one more time", "I have one point one of them liked",
        "update to two point three two days ago", "three point one four", "one ninety two dot five", "v18 dot 3 dot 1",
        "one hundred and five point two", "good point one of them", "open file one dot swift", "the 18.3.1 build",
    ])
    func ordinarySpeechStays(text: String) {
        #expect(cleanup.clean(text) == text)
    }
}
