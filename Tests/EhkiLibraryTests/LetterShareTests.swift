import Testing
@testable import EhkiLibrary

struct LetterShareTests {
    @Test(arguments: [
        ("هعمل ديبلوي للنسخة الجديدة بعد الغدا.", 5),
        ("Can you check why the first load is slow?", 0),
        ("ابعتلي الـ screenshot بتاع صفحة الدفع لو سمحت.", 4),
        ("و this is a long English sentence", 1),
        ("ده كلام عربي طويل جدا وفيه حرف واحد بس a", 4),
    ])
    func arabicLettersDecideTheColours(text: String, bars: Int) {
        #expect(LetterShare.arabicBars(in: text) == bars)
    }

    @Test func textWithoutLettersHasNoShare() {
        #expect(LetterShare.arabicBars(in: "12:30 ٤٥") == nil)
    }
}
