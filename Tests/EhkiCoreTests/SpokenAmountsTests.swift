import EhkiCore
import Testing

struct SpokenAmountsTests {
    private let cleanup = Cleanup(words: WordList(own: [], builtIn: BuiltInWords.developer))

    @Test(arguments: [
        ("الفاتورة تلتمية اتنين وتمانين جنيه", "الفاتورة 382 جنيه"),
        ("الفاتورة تلتمية واتنين وتمانين جنيه", "الفاتورة 382 جنيه"),
        ("ثلاثمائة واثنان وثمانون كتابا", "382 كتابا"),
        ("تلتمية و اتنين و تمانين", "382"),
        ("تلاتة وعشرين يوم", "23 يوم"),
        ("الميزانية مليونين جنيه", "الميزانية 2 مليون جنيه"),
        ("فاضل حداشر يوم", "فاضل 11 يوم"),
        ("استنى تلاتين ثانية", "استنى 30 ثانية"),
        ("محتاجين ميه خمسة وسبعين كرسي", "محتاجين 175 كرسي"),
        ("خمس مية وعشرين صفحة", "520 صفحة"),
        ("عندنا ألف وستمية يوزر", "عندنا 1600 يوزر"),
        ("تلات تلاف وخمسين واحد", "تلات تلاف وخمسين واحد"),
        ("تلات تلاف وخمسين كتاب", "3050 كتاب"),
        ("خمستلاف ميتين جنيه", "5200 جنيه"),
        ("دفع ألف وميتين", "دفع 1200"),
        ("المرتب تمنتاشر ألف وخمسمية", "المرتب 18500"),
        ("مية وعشرين ألف جنيه", "120000 جنيه"),
        ("مليون وتلتمية ألف جنيه", "1300000 جنيه"),
        ("اتنين مليون وربعمية ألف", "2400000"),
        ("خمسة وعشرين مليون جنيه", "25 مليون جنيه"),
        ("ثلاثة ملايين نسمة", "3 ملايين نسمة"),
        ("ألفين جنيه", "2000 جنيه"),
        ("ستين سنة", "60 سنة"),
        ("ألف وخمسة نقطة تلاتة", "1005.3"),
        ("دفع بتلتمية جنيه وتلتمية وخمسين كمان", "دفع بـ 300 جنيه و 350 كمان"),
        ("من عشرين لتلاتين", "من 20 لـ 30"),
        ("الخمسة وعشرين جنيه", "الـ 25 جنيه"),
    ])
    func arabicAmounts(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("It costs three hundred eighty-two pounds", "It costs 382 pounds"),
        ("three hundred and eighty two", "382"),
        ("We need a hundred and twenty chairs", "We need 120 chairs"),
        ("eighteen thousand five hundred", "18500"),
        ("two thousand and five users", "2005 users"),
        ("fifteen hundred dollars", "1500 dollars"),
        ("one million two hundred thousand", "1200000"),
        ("twenty five million people", "25 million people"),
        ("Twelve people came", "12 people came"),
        ("one hundred and five point two", "105.2"),
        ("twenty to thirty million", "20 to 30 million"),
        ("from two hundred thousand to two hundred and five thousand", "from 200000 to 205000"),
    ])
    func englishAmounts(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("اتولد سنة ألف تسعمية تلاتة وتسعين", "اتولد سنة 1993"),
        ("في ألفين ستة وعشرين", "في 2026"),
        ("سنة ألفين وستة وعشرين", "سنة 2026"),
        ("من سنة ألفين", "من سنة 2000"),
        ("we ship in twenty twenty-six", "we ship in 2026"),
        ("the twenty twenty-six plan", "the 2026 plan"),
        ("born in nineteen ninety three", "born in 1993"),
        ("يوم سبعة وعشرين نوفمبر", "يوم 27 نوفمبر"),
        ("سبعة وعشرين رمضان", "27 رمضان"),
        ("تمانية وتلاتين في المية", "38 في المية"),
        ("thirty eight percent", "38 percent"),
    ])
    func yearsDatesAndPercent(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        ("الساعة خمسة", "الساعة 5"),
        ("الساعة عشرة ونص", "الساعة 10:30"),
        ("الساعة عشرة وربع", "الساعة 10:15"),
        ("الساعة عشرة وتلت", "الساعة 10:20"),
        ("الساعة عشرة إلا ربع", "الساعة 9:45"),
        ("الساعة عشرة إلا تلت", "الساعة 9:40"),
        ("الساعة عشرة وخمسة", "الساعة 10:05"),
        ("الساعة عشرة وعشرة", "الساعة 10:10"),
        ("الساعة عشرة إلا خمسة", "الساعة 9:55"),
        ("الساعة عشرة ونص وخمسة", "الساعة 10:35"),
        ("الساعة عشرة ونص إلا خمسة", "الساعة 10:25"),
        ("الساعة واحدة إلا ربع", "الساعة 12:45"),
        ("الساعة اتناشر و نص بالليل", "الساعة 12:30 بالليل"),
        ("الساعة خمسة وعشرين دقيقة", "الساعة 5:20"),
        ("من الساعة تلاتة ونص للساعة خمسة إلا ربع", "من الساعة 3:30 للساعة 4:45"),
        ("الساعة حوالي سبعة وتلت", "الساعة حوالي 7:20"),
        ("صحيت سبعة ونص الصبح", "صحيت 7:30 الصبح"),
        ("هكلمك ستة ونص إلا خمسة", "هكلمك 6:25"),
        ("في الساعة الخامسة والنصف", "في الساعة 5:30"),
        ("الساعة العاشرة إلا ثلثا", "الساعة 9:40"),
        ("at five thirty pm", "at 5:30 pm"),
        ("call me at five thirty tomorrow", "call me at 5:30 tomorrow"),
        ("half past five", "5:30"),
        ("a quarter to one", "12:45"),
        ("twenty past seven", "7:20"),
        ("five o'clock", "5 o'clock"),
    ])
    func times(heard: String, written: String) {
        #expect(cleanup.clean(heard) == written)
    }

    @Test(arguments: [
        "واحد صاحبي", "اتنين", "خمسة جنيه", "عشر دقايق", "one of them", "ten people", "عشرة",
        "عايز مية", "مية مية", "مية في المية", "ازازة مية وعشرين رغيف", "ست كبيرة", "ست وعشرين راجل", "الست دي", "فيه ستين قاعدين",
        "المخزن فيه مئة ألف وثلاثون ألفا", "بنراجع من كل ألف تسعمية وخمسين", "بلاش أي أربعين حجة", "خمسمئة واثنتا عشرة صفحة",
        "ألف شكر", "ألف مبروك", "ألفين مبروك", "ألف ألف مبروك", "مليون جنيه", "مليون ونص", "a million thanks", "a hundred times", "one hundred percent",
        "الناس ميتين من الضحك", "في ستين داهية", "أم أربعة وأربعين", "حاجة وعشرين سنة",
        "صفر عشرة خمسة وعشرين تلاتين اتنين وأربعين", "صفر عشرة، خمسة وعشرين، تلاتين", "zero ten twenty five thirty", "three eighty two",
        "يوم التلات وعشرين", "يوم الأربع", "القرن العشرين", "الخامس والعشرين", "الخمسة والعشرين ألف", "الدور التلاتين",
        "عشرين تلاتين واحد", "خمسة وعشرين واحد", "تلتمية واحد", "خمس عشر سنين", "مية وعشرين وخمسين", "كام ألف وخمسمية", "كل واحد وعشرين جنيه",
        "انتي تسعين ورا إيه", "وسط ملايين الناس", "من عشرين لتلاتين ألف", "تلتمية ونص", "خمس تلاف ومتين", "عشرين، تلاتين ألف", "ستين ألف واربعمة ريال", "نص مليون وخمسين ألف",
    ])
    func wordsWithAnotherReadingStay(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test(arguments: [
        "twenty-first century", "twenty second clip", "fifty-fifty", "twenty-four seven", "twenty-something", "twenty twenty vision", "twenty thirty people",
        "it costs nineteen ninety nine", "for twenty twenty-five", "two or three hundred", "twenty-one, twenty-two hundred", "twenty-five or thirty thousand miles", "two thousand, three hundred",
        "a few hundred", "half a million", "Ocean's Eleven", "five thirty", "sold at five fifty", "at five fifty dollars", "from quarter to five people", "ten to five", "which one am I",
    ])
    func englishWithAnotherReadingStays(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test(arguments: [
        "الساعة خمسة وعشرين", "الساعة خمسة وخمسة طلاب وصلوا", "الساعة خمسة ونص ساعة", "الساعة خمسة أو ستة", "الساعة سبعة أربعة وأربعين",
        "ساعة إلا ربع", "عشرة إلا ربع", "ستة ونص وخمسة", "الساعة التانية", "الساعة كام",
    ])
    func unclearTimesStay(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test(arguments: [
        "الساعة 5 ونص", "الساعة 10 إلا تلت", "الساعة 5:30", "18 ألف", "450 ألف جنيه", "3 مليون وخمسمية ألف", "مية 20", "20 خمسة وعشرين", "1,500 وخمسين", "و500 ألف دولار",
    ])
    func digitsTheListenerWroteStay(text: String) {
        #expect(cleanup.clean(text) == text)
    }

    @Test func wordsAndDigitsInOneLine() {
        #expect(cleanup.clean("عندي 35 bug منهم خمستاشر critical الساعة 5 ونص") == "عندي 35 bug منهم 15 critical الساعة 5 ونص")
    }

    @Test func cleaningTwiceChangesNothingMore() {
        let once = cleanup.clean("الساعة عشرة إلا تلت دفع تلتمية اتنين وتمانين جنيه وخمسة وعشرين مليون")
        #expect(cleanup.clean(once) == once)
    }

    @Test func ownWordsKeepTheirNumbers() {
        let own = Cleanup(words: WordList(own: [Word(written: "Studio 54", heard: ["ستوديو أربعة وخمسين"]), Word(written: "شارع التسعين", heard: ["شارع تسعين"])]))
        #expect(own.clean("قابلني في ستوديو أربعة وخمسين بعد خمستاشر دقيقة") == "قابلني في Studio 54 بعد 15 دقيقة")
        #expect(own.clean("ساكن في شارع تسعين") == "ساكن في شارع التسعين")
    }

    private static let units = ["", "واحد", "اتنين", "تلاتة", "أربعة", "خمسة", "ستة", "سبعة", "تمانية", "تسعة", "عشرة", "حداشر", "اتناشر", "تلتاشر", "أربعتاشر", "خمستاشر", "ستاشر", "سبعتاشر", "تمنتاشر", "تسعتاشر"]
    private static let tens = ["", "", "عشرين", "تلاتين", "أربعين", "خمسين", "ستين", "سبعين", "تمانين", "تسعين"]
    private static let hundreds = ["", "مية", "ميتين", "تلتمية", "ربعمية", "خمسمية", "ستمية", "سبعمية", "تمنمية", "تسعمية"]
    private static let formalUnits = ["", "واحد", "اثنان", "ثلاثة", "أربعة", "خمسة", "ستة", "سبعة", "ثمانية", "تسعة", "عشرة", "أحد عشر", "اثنا عشر", "ثلاثة عشر", "أربعة عشر", "خمسة عشر", "ستة عشر", "سبعة عشر", "ثمانية عشر", "تسعة عشر"]
    private static let formalTens = ["", "", "عشرون", "ثلاثون", "أربعون", "خمسون", "ستون", "سبعون", "ثمانون", "تسعون"]
    private static let formalHundreds = ["", "مائة", "مائتان", "ثلاثمائة", "أربعمائة", "خمسمائة", "ستمائة", "سبعمائة", "ثمانمائة", "تسعمائة"]
    private static let englishUnits = ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let englishTens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

    private static func arabic(_ number: Int, formal: Bool, joined: Bool) -> String {
        let units = formal ? formalUnits : units
        let tens = formal ? formalTens : tens
        let hundreds = formal ? formalHundreds : hundreds
        var parts: [String] = []
        let thousands = number / 1000
        if thousands == 1 { parts.append("ألف") } else if thousands == 2 { parts.append(formal ? "ألفان" : "ألفين") }
        else if (3...10).contains(thousands) { parts.append(units[thousands] + " آلاف") } else if thousands > 10 { parts.append(arabic(thousands, formal: formal, joined: joined) + " ألف") }
        if number % 1000 >= 100 { parts.append(hundreds[number % 1000 / 100]) }
        let rest = number % 100
        if rest > 0 { parts.append(rest < 20 ? units[rest] : rest % 10 == 0 ? tens[rest / 10] : units[rest % 10] + " و" + tens[rest / 10]) }
        return parts.joined(separator: joined ? " و" : " ")
    }

    private static func english(_ number: Int, and: Bool) -> String {
        if number >= 1000 { return english(number / 1000, and: and) + " thousand" + (number % 1000 == 0 ? "" : (and && number % 1000 < 100 ? " and " : " ") + english(number % 1000, and: and)) }
        if number >= 100 { return englishUnits[number / 100] + " hundred" + (number % 100 == 0 ? "" : (and ? " and " : " ") + english(number % 100, and: and)) }
        return number < 20 ? englishUnits[number] : englishTens[number / 10] + (number % 10 == 0 ? "" : "-" + englishUnits[number % 10])
    }

    @Test(arguments: 0..<8)
    func everySpelledNumberIsRightOrLeftAlone(part: Int) {
        let sample = Array(11..<10000) + stride(from: 10007, to: 1_000_000, by: 997)
        for number in sample where number % 8 == part {
            for spelled in [
                Self.arabic(number, formal: false, joined: false), Self.arabic(number, formal: false, joined: true), Self.arabic(number, formal: true, joined: true),
                Self.english(number, and: false), Self.english(number, and: true),
            ] {
                let written = cleanup.clean("x: " + spelled + " z")
                let mayStay = [60, 100, 200, 1000, 2000].contains(number) || number % 100 == 1 && number > 100
                #expect(written == "x: \(number) z" || mayStay && written == "x: \(spelled) z", "\(spelled)")
            }
        }
    }

    @Test func everyHourAndQuarter() {
        let hours = ["واحدة", "اتنين", "تلاتة", "أربعة", "خمسة", "ستة", "سبعة", "تمانية", "تسعة", "عشرة", "حداشر", "اتناشر"]
        let minutes = [("ونص", 30), ("وربع", 15), ("وتلت", 20), ("إلا ربع", -15), ("إلا تلت", -20), ("وخمسة", 5), ("وعشرة", 10), ("إلا خمسة", -5), ("إلا عشرة", -10), ("ونص وخمسة", 35), ("ونص إلا خمسة", 25)]
        for (index, hour) in hours.enumerated() {
            for (spoken, offset) in minutes {
                let total = ((index + 1) * 60 + offset + 720) % 720
                let minute = total % 60
                let expected = "\(total / 60 == 0 ? 12 : total / 60):\(minute < 10 ? "0" : "")\(minute)"
                #expect(cleanup.clean("الساعة \(hour) \(spoken)") == "الساعة \(expected)")
            }
        }
    }
}
