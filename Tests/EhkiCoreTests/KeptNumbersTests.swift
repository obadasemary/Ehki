import EhkiCore
import Testing

struct KeptNumbersTests {
    @Test(arguments: [
        ("الاجتماع الساعة ٥:٣٠ مش ٦", "The meeting is at 5:30, not 6."), ("الفاتورة ١٬٢٥٠ جنيه", "The bill is 1,250 pounds."),
        ("الفاتورة 1250", "The bill is 1,250."), ("محتاج 100 الف جنيه قبل يوم 15", "I need 100,000 pounds before the 15th."),
        ("الشقة ب 1.5 مليون", "The apartment is 1,500,000."), ("الشقة ب 1.5 مليون", "The apartment is 1.5 million."),
        ("دي المرة ال 2", "This is the second time."), ("محتاجين 2 كمان", "We need two more."), ("الساعة 9 الا ربع", "At 8:45."),
        ("نزل version 18.3.1", "Version 18.3.1 is out."), ("اكتب 007", "Write 007."), ("مفيش ارقام", "There are 3 numbers."),
        ("في المية ½", "Half a percent."), ("رقم 99999999999999999999999", "Number 99999999999999999999999."),
    ])
    func aGoodTranslationPasses(spoken: String, english: String) {
        #expect(TranslationText.keepsNumbers(of: spoken, in: english))
    }

    @Test(arguments: [
        ("اتولد سنة 1427", "Born in 1437."), ("الفاتورة 382", "The bill is 328."), ("الاجتماع الساعة 5:30", "The meeting is at 5."),
        ("الشقة ب 1.5 مليون", "The apartment is 1 million."), ("محتاج 100 الف", "I need 10,000."), ("محتاجين 2 كمان", "We need more."),
        ("الفاتورة 1,250", "The bill is 1 and 250."), ("35 bug منهم 12 critical", "35 bugs, some critical."), ("عندي 20 سنة", "I am twenty-two."),
        ("رقم 99999999999999999999999", "Number 9."),
    ])
    func aMissingNumberIsCaught(spoken: String, english: String) {
        #expect(!TranslationText.keepsNumbers(of: spoken, in: english))
    }
}
