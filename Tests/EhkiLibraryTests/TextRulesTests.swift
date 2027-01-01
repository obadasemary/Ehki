import EhkiLibrary
import Testing

struct TextRulesTests {
    @Test(arguments: [
        ("إجتماع", "اجتماع"),
        ("أحمد آسف", "احمد اسف"),
        ("\u{0627}\u{0654}حمد", "احمد"),
        ("مدرسة", "مدرسه"),
        ("مستشفى", "مستشفي"),
        ("مُحَمَّدٌ", "محمد"),
        ("الـ Build", "ال build"),
        ("Café", "cafe"),
        ("الساعة ٥", "الساعه 5"),
        ("\u{200F}سلام\u{200E}", "سلام"),
    ])
    func spellingsThatMeanTheSameAreEqual(one: String, other: String) {
        #expect(TextRules.folded(one) == TextRules.folded(other))
    }

    @Test(arguments: [("كلب", "قلب"), ("build", "built"), ("مسؤول", "مسول")])
    func differentWordsStayDifferent(one: String, other: String) {
        #expect(TextRules.folded(one) != TextRules.folded(other))
    }

    @Test(arguments: [
        ("", 0),
        ("  \n ، . ", 0),
        ("أنا رايح السوق", 3),
        ("الـ build بتاع الـ Bitrise واقع", 4),
        ("خلص و merge كمان", 3),
        ("Don't push at 5:30", 4),
        ("واقع،ابعت لي", 3),
        ("تمام ... - ماشي؟", 2),
        ("مُحَمَّدٌ جه", 2),
        ("i/o", 1),
    ])
    func countsWords(text: String, count: Int) {
        #expect(TextRules.wordCount(text) == count)
    }
}
