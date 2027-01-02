import EhkiLibrary
import Foundation

enum SaidFact: Hashable {
    case number(Double)
    case weekday(Int)
    case month(Int)
    case relative(String)
    case morning
    case evening
}

struct SaidFacts {
    private var claims: [Set<SaidFact>] = []
    private(set) var all: Set<SaidFact> = []
    var isEmpty: Bool { claims.isEmpty }

    init(_ text: String) {
        let text = Self.plain(text)
        readCharacters(text)
        readWords(text)
        for claim in claims { all.formUnion(claim) }
    }

    func areSaid(in source: SaidFacts) -> Bool { claims.allSatisfy { !$0.isDisjoint(with: source.all) } }

    private static func folded(_ text: String) -> String {
        TextRules.folded(text).replacingOccurrences(of: "ı", with: "i").replacingOccurrences(of: "ß", with: "ss")
    }

    private static func plain(_ text: String) -> String {
        Self.folded(text).replacingOccurrences(of: "٫", with: ".").replacing(/([0-9])[,٬](?=[0-9]{3}(?![0-9]))/) { $0.output.1 }
    }

    private mutating func readCharacters(_ text: String) {
        for match in text.matches(of: /(?:星期|礼拜|周|週)([一二三四五六日天])(?!间|間)/) {
            guard let day = Array("日一二三四五六").firstIndex(of: match.output.1.first!) ?? (match.output.1 == "天" ? 0 : nil) else { continue }
            claims.append([.weekday(day)])
        }
        for match in text.matches(of: /([日月火水木金土])曜/) {
            claims.append([.weekday(Array("日月火水木金土").firstIndex(of: match.output.1.first!)!)])
        }
        for match in text.matches(of: /([一二三四五六七八九十百]+)(月|日|時|时|点|分|人|個|个|万|千|年|週|周|天|号|%|％|割|つ)/) {
            guard let number = Self.chinese(String(match.output.1)) else { continue }
            let scale = (["万": 10_000, "千": 1000] as [String: Double])[String(match.output.2)] ?? 1
            claims.append(match.output.2 == "月" ? [.month(number)] : [.number(Double(number) * scale)])
        }
        for (phrase, name) in Self.phrases where text.contains(phrase) { claims.append([.relative(name)]) }
    }

    private static func chinese(_ text: String) -> Int? {
        var total = 0
        var digit = 0
        for character in text {
            switch character {
            case "百": total += max(1, digit) * 100; digit = 0
            case "十": total += max(1, digit) * 10; digit = 0
            default:
                guard let value = Array("一二三四五六七八九").firstIndex(of: character) else { return nil }
                digit = value + 1
            }
        }
        return total + digit
    }

    private mutating func readWords(_ text: String) {
        let words = text.matches(of: /[0-9]+(?:\.[0-9]+)?|[\p{L}\p{M}]+/).map { String($0.output) }
        var run: [Double] = []
        func value(_ run: [Double]) -> Double {
            var total = 0.0
            var current = 0.0
            for number in run {
                if number >= 1000 {
                    total += max(1, current) * number
                    current = 0
                } else if number == 100, (2...9).contains(current) {
                    current *= 100
                } else {
                    current += number
                }
            }
            return total + current
        }
        func close() {
            guard !run.isEmpty else { return }
            let isScaled = run.dropFirst().contains { $0 >= 1000 }
            claims.append([.number(value(run))])
            if !isScaled, run.count > 1 { all.formUnion(run.map { .number($0) }) }
            run = []
        }
        for (index, word) in words.enumerated() {
            if let number = Double(word) {
                close()
                let next = index + 1 < words.count ? words[index + 1] : ""
                if ["月"].contains(where: next.hasPrefix) { claims.append([.month(Int(number)), .number(number)]) } else { run = [number] }
                if Self.scales[next] == nil { close() }
                continue
            }
            let forms = Self.forms(of: word)
            if let scale = forms.lazy.compactMap({ Self.scales[$0] }).first {
                run.append(scale)
                continue
            }
            let number = forms.lazy.compactMap { Self.numbers[$0] }.first
            let others = Set(forms.flatMap { Self.named[$0] ?? [] })
            if let number, others.isEmpty {
                run.append(number)
                continue
            }
            close()
            guard !others.isEmpty else { continue }
            claims.append(others.union(number.map { [.number($0)] } ?? []))
        }
        close()
    }

    private static func forms(of word: String) -> [String] {
        guard word.unicodeScalars.contains(where: { (0x0600...0x06FF).contains($0.value) }) else { return [word] }
        var found = [word]
        for prefix in ["و", "ف", "ب", "ل", "ع", "ك"] where word.hasPrefix(prefix) && word.count > 3 {
            let rest = String(word.dropFirst())
            found.append(rest)
            if prefix == "ل", rest.hasPrefix("ل") { found.append("ا" + rest) }
            if prefix == "و" { found += forms(of: rest).dropFirst() }
        }
        return found + found.filter { $0.hasPrefix("ال") && $0.count > 4 }.map { String($0.dropFirst(2)) }.filter { !["حد"].contains($0) }
    }

    private static func table<Value>(_ rows: [(Value, String)]) -> [String: Value] {
        Dictionary(rows.flatMap { value, words in words.split(separator: " ").map { (Self.folded(String($0)), value) } }) { first, _ in first }
    }

    private static let scales: [String: Double] = table([
        (1000, "thousand thousands k الف الاف تلاف tausend mil mille milliers bin"),
        (1_000_000, "million millions مليون ملايين millionen millon millones milhao milhoes milyon"),
        (1_000_000_000, "billion billions مليار مليارات milliarde milliarden milliard milliards bilhao bilhoes milyar"),
    ])

    private static let numbers: [String: Double] = table([
        (2, "two twice اتنين اثنين اثنان مرتين يومين ساعتين اسبوعين شهرين سنتين zwei dos deux dois duas iki"),
        (3, "three تلاته تلات تلت ثلاثه ثلاث drei tres trois uc"),
        (4, "four اربعه اربع vier cuatro quatre quatro dort"),
        (5, "five خمسه خمس funf cinco cinq bes"),
        (6, "six سته ست sechs seis alti"),
        (7, "seven سبعه سبع sieben siete sept sete yedi"),
        (8, "eight تمانيه تمنيه تمن تمان ثمانيه ثماني acht ocho huit oito sekiz"),
        (9, "nine تسعه تسع neun nueve neuf nove dokuz"),
        (10, "ten عشره عشر zehn diez dix dez"),
        (11, "eleven حداشر elf once onze"),
        (12, "twelve اتناشر zwolf doce douze doze"),
        (13, "thirteen تلتاشر dreizehn trece treize treze"), (14, "fourteen اربعتاشر vierzehn catorce quatorze"),
        (15, "fifteen خمستاشر funfzehn quince quinze"), (16, "sixteen ستاشر sechzehn dieciseis seize dezesseis"),
        (17, "seventeen سبعتاشر siebzehn diecisiete dezessete"), (18, "eighteen تمنتاشر achtzehn dieciocho dezoito"),
        (19, "nineteen تسعتاشر neunzehn diecinueve dezenove"),
        (20, "twenty عشرين عشرون zwanzig veinte vingt vinte yirmi"), (30, "thirty تلاتين ثلاثين ثلاثون dreissig treinta trente trinta otuz"),
        (40, "forty اربعين اربعون vierzig cuarenta quarante quarenta kirk"), (50, "fifty خمسين خمسون funfzig cincuenta cinquante cinquenta elli"),
        (60, "sixty ستين ستون sechzig sesenta soixante sessenta altmis"), (70, "seventy سبعين سبعون siebzig setenta yetmis"),
        (80, "eighty تمانين ثمانين ثمانون achtzig ochenta oitenta seksen"), (90, "ninety تسعين تسعون neunzig noventa doksan"),
        (100, "hundred ميه مئه مائه hundert cien ciento cent cem cento yuz"), (200, "ميتين مئتين"), (300, "تلتميه ثلاثمئه"),
        (400, "ربعميه اربعمئه"), (500, "خمسميه خمسمئه"), (600, "ستميه"), (700, "سبعميه"), (800, "تمنميه"), (900, "تسعميه"),
    ])

    private static let named: [String: Set<SaidFact>] = {
        let days = [
            "sunday الحد الاحد sonntag domingo dimanche pazar", "monday الاتنين الاثنين montag lunes lundi segunda pazartesi",
            "tuesday التلات التلاتاء الثلاثاء dienstag martes mardi terca sali", "wednesday الاربع الاربعاء mittwoch miercoles mercredi quarta carsamba",
            "thursday الخميس خميس donnerstag jueves jeudi quinta persembe", "friday الجمعه جمعه freitag viernes vendredi sexta cuma",
            "saturday السبت سبت samstag sonnabend sabado samedi cumartesi",
        ]
        let months = [
            "january يناير januar enero janvier janeiro ocak", "february فبراير februar febrero fevrier fevereiro subat", "march مارس marz marzo mars marco mart",
            "april ابريل abril avril nisan", "مايو mai mayo maio mayis", "june يونيو يونيه juni junio juin junho haziran",
            "july يوليو يوليه juli julio juillet julho temmuz", "august اغسطس agosto aout agustos", "september سبتمبر septiembre septembre setembro eylul",
            "october اكتوبر oktober octubre octobre outubro ekim", "november نوفمبر noviembre novembre novembro kasim",
            "december ديسمبر dezember diciembre decembre dezembro aralik",
        ]
        let others: [(SaidFact, String)] = [
            (.relative("today"), "today tonight النهارده انهارده اليوم heute hoy aujourd hoje bugun الليله"),
            (.relative("tomorrow"), "tomorrow بكره بكرا غدا manana demain amanha yarin"),
            (.relative("yesterday"), "yesterday امبارح امس gestern ayer hier ontem dun"),
            (.morning, "am الصبح صباحا morning"), (.evening, "pm مساء العصر بالليل الضهر المغرب العشا afternoon evening night noon tonight"),
        ]
        var found: [String: Set<SaidFact>] = [:]
        func add(_ fact: SaidFact, _ words: String) {
            for word in words.split(separator: " ") { found[Self.folded(String(word)), default: []].insert(fact) }
        }
        for (index, words) in days.enumerated() { add(.weekday(index), words) }
        for (index, words) in months.enumerated() { add(.month(index + 1), words) }
        for (fact, words) in others { add(fact, words) }
        return found
    }()

    private static let phrases: [(String, String)] = {
        let rows: [(String, [String])] = [
            ("next week", ["next week", "الاسبوع الجاي", "الاسبوع اللي جاي", "الاسبوع القادم", "الاسبوع المقبل", "nachste woche", "nachsten woche", "proxima semana",
                "semana que viene", "semaine prochaine", "semana que vem", "gelecek hafta", "onumuzdeki hafta", "来週", "下周", "下週"]),
            ("next month", ["next month", "الشهر الجاي", "الشهر اللي جاي", "الشهر القادم", "الشهر المقبل", "nachsten monat", "proximo mes", "mes que viene",
                "mois prochain", "mes que vem", "gelecek ay", "来月", "下个月"]),
            ("next year", ["next year", "السنه الجايه", "السنه اللي جايه", "العام القادم", "nachstes jahr", "ano que viene", "proximo ano", "annee prochaine",
                "ano que vem", "gelecek yil", "来年", "明年"]),
            ("weekend", ["weekend", "ويك اند", "عطله نهايه الاسبوع", "نهايه الاسبوع", "wochenende", "fin de semana", "fim de semana", "hafta sonu", "週末", "周末"]),
            ("today", ["今日", "今天", "本日"]), ("tomorrow", ["明日", "明天"]), ("yesterday", ["昨日", "昨天"]),
            ("month may", ["in may ", "by may ", "of may ", "until may "]),
        ]
        return rows.flatMap { name, phrases in
            phrases.map { ($0.hasPrefix("ال") ? String($0.dropFirst()) : $0, name) }
        }
    }()
}
