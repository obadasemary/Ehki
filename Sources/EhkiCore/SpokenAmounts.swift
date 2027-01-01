import Foundation

enum SpokenAmounts {
    struct Change {
        let range: Range<String.Index>
        let text: String
    }

    static func changes(in text: String) -> [Change] {
        let line = SpokenLine(text)
        guard line.words.contains(where: { starters.contains($0) || SpokenTime.hasCue($0) }) else { return [] }
        var changes: [Change] = []
        var runs: [(run: NumberRun, change: Change?)] = []
        var index = 0
        while index < line.words.count {
            if let time = SpokenTime.read(at: index, in: line) {
                if let change = time.change { changes.append(change) }
                index = time.next
            } else if let run = NumberRun(at: index, in: line) {
                runs.append((run, change(for: run, in: line)))
                index = run.next
            } else {
                index += 1
            }
        }
        return (changes + settled(withoutSharedScale(runs, in: line), in: line)).sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func settled(_ runs: [(run: NumberRun, change: Change?)], in line: SpokenLine) -> [Change] {
        var result: [Change] = []
        var chain: [(run: NumberRun, change: Change?)] = []
        func close() {
            let isSplit = chain.dropLast().contains { $0.run.hasMagnitude }
            let isReadOut = chain.contains { $0.run.hasZero }
            if chain.count == 1 || !isSplit && !isReadOut { result += chain.compactMap(\.change) }
            chain = []
        }
        for item in runs {
            if let last = chain.last, last.run.next != item.run.start || !line.onlyComma(before: item.run.start) { close() }
            chain.append(item)
        }
        close()
        return result
    }

    private static func withoutSharedScale(_ runs: [(run: NumberRun, change: Change?)], in line: SpokenLine) -> [(run: NumberRun, change: Change?)] {
        var runs = runs
        for index in runs.indices.dropFirst() {
            let first = runs[index - 1].run
            let second = runs[index].run
            let isLinked = second.start == first.next && second.prefix == "ل" && line.touches(second.start)
                || second.start == first.next + 1 && line.touches(first.next) && line.touches(second.start) && alternatives.contains(line.words[first.next])
                || second.start == first.next && line.onlyComma(before: second.start)
            guard isLinked, second.mayShareScale, !first.mayShareScale, Amount(second.items)?.keepsScale != true else { continue }
            runs[index - 1].change = nil
            runs[index].change = nil
        }
        return runs
    }

    private static func change(for run: NumberRun, in line: SpokenLine) -> Change? {
        guard let amount = Amount(run.items), isClear(amount, run: run, in: line) else { return nil }
        var digits = amount.digits
        var end = run.next
        if let part = line.runAfterPoint(at: run.next) {
            guard amount.value > 99, !amount.keepsScale, let decimals = Amount(part.items), decimals.value < 100, part.prefix.isEmpty,
                  line.standsAlone(from: part.start, to: part.next), line.runAfterPoint(at: part.next) == nil, line.follower(part.next) != "of" else { return nil }
            digits += "." + decimals.digits
            end = part.next
        }
        let range = line.tokens[run.start].range.lowerBound..<line.tokens[end - 1].range.upperBound
        return Change(range: range, text: SpokenNumbers.written(run.prefix) + digits)
    }

    private static func isClear(_ amount: Amount, run: NumberRun, in line: SpokenLine) -> Bool {
        let before = line.touches(run.start) ? line.words[run.start - 1] : nil
        let after = line.follower(run.next)
        let first = run.items[0].word
        let isSingle = run.items.count == 1
        let isJoined = run.prefix == "و" || before == "و"
        guard line.standsAlone(from: run.start, to: run.next), !(before.map(SpokenNumbers.joiners.contains) ?? false) else { return false }
        if let after, praise.contains(after) || ordinals.contains(after) { return false }
        if let before, vague.contains(before) && amount.startsWithScale || fractions.contains(before) && run.prefix != "ل" { return false }
        if let before, isBrokenNumber(before) || before.contains(where: \.isNumber) { return false }
        if after.map(isBrokenNumber) == true { return false }
        if let next = after == "و" ? line.follower(run.next + 1) : after?.hasPrefix("و") == true ? after.map({ String($0.dropFirst()) }) : nil, looksLikeNumber(next) { return false }
        if run.prefix == "وال" { return false }
        if amount.value >= 1000, let after, countedScales.contains(after) { return false }
        if before == "كل", run.items.count > 1, amount.startsWithScale, !run.items[1].isJoined { return false }
        if before == "اي", isSingle { return false }
        if before == "ام", amount.value == 44 { return false }
        if isJoined, let word = before == "و" ? line.words[max(0, run.start - 2)] : before, countedScales.contains(word) || looksLikeNumber(word) { return false }
        if isSingle, ["ميتي", "مايتي", "ماتين"].contains(first), !line.raw(run.items[0].index).contains("ئ") { return false }
        if isSingle, ["تسعين", "تسعون"].contains(first), isSeeking(before: before, after: after) { return false }
        let hasArticle = run.prefix.hasSuffix("ال") || run.prefix == "لل" || before == "ال"
        if line.hasFraction(at: run.next), amount.value % 100 == 0 || amount.keepsScale { return false }
        if first == "واحد", let before, ["كل", "اي", "ولا"].contains(before) { return false }
        if ["ميه", "مايه"].contains(first), !line.raw(run.items[0].index).contains("ئ"), let before, water.contains(before) { return false }
        if first == "ميتين", let before, dead.contains(before) { return false }
        if first == "واحد" || first == "one", hasArticle { return false }
        if run.isEnglish {
            if line.isNameLike(run.items[0].index) || amount.value % 10 == 1 && after == "of" { return false }
            if after == "past" || after == "something" || after == "odd" { return false }
            if after == "to", amount.value < 60, line.touches(run.next + 1), let hour = NumberRun(at: run.next + 1, in: line).flatMap({ Amount($0.items) }), hour.value <= 12 { return false }
            if amount.isYear, !isYearClear(amount, before: before, after: after) { return false }
        }
        if amount.isMagnitude {
            if first == "الفين", before.map(yearWords.contains) == true { return true }
            return !hasArticle && !amount.isRoundWord && after.map(measures.contains) == true
        }
        if isSingle || amount.isPlainPair {
            return amount.value > 10 && !hasArticle && !(isJoined && amount.isRoundTens)
        }
        return true
    }

    private static func isYearClear(_ amount: Amount, before: String?, after: String?) -> Bool {
        if let after, measures.contains(after) || ["vision", "hindsight", "percent", "minutes", "seconds", "hours", "days", "people"].contains(after) { return false }
        if let before, yearCues.contains(before) { return amount.value % 100 < 30 || amount.value % 10 > 0 || before == "year" }
        if let before, ["at", "for", "costs", "cost", "pay", "paid", "only", "price", "is", "was", "about", "around"].contains(before) { return false }
        return amount.value > 2000 && (amount.value % 100 < 30 && amount.value % 100 != 20 || amount.value % 10 > 0)
    }

    private static func isSeeking(before: String?, after: String?) -> Bool {
        if let before, ["ما", "ماذا", "الذي", "اللي", "التي", "انت", "انتي", "انك", "انكم", "من"].contains(before), after?.hasPrefix("ل") == true || before != "من" { return true }
        return after.map { $0.hasPrefix("ور") || $0.hasPrefix("الي") || $0.hasPrefix("ل") || ["خلف", "نحو"].contains($0) } ?? false
    }

    private static func looksLikeNumber(_ word: String) -> Bool {
        guard !NumberRun.parts.contains(word) else { return false }
        return word == "متين" || ["اتنت", "تلات", "تلال", "اربع", "خمس", "ستم", "سبع", "تمان", "تماي", "تمن", "تسع", "ميت", "مايت", "مات"].contains { word.hasPrefix($0) }
    }

    private static func isBrokenNumber(_ word: String) -> Bool {
        guard word.hasSuffix("ميه") || word.hasSuffix("مايه") || word.hasSuffix("لاف") else { return false }
        return ["تلت", "تلات", "ربع", "خمس", "ست", "سبع", "سيع", "تمن", "تمان", "تماي", "تسع"].contains { word.contains($0) }
    }

    static let measures: Set<String> = [
        "جنيه", "جنيها", "دولار", "دولارا", "يورو", "ريال", "ريالا", "درهم", "دينار", "ليره", "متر", "مترا", "كيلو", "كيلومتر", "جرام", "سنه", "عام", "عاما", "فدان",
        "dollars", "pounds", "euros", "meters", "metres", "kilometers", "kilometres", "kilos", "miles", "years",
    ]
    static let fractions: Set<String> = ["نص", "نصف", "ربع", "تلت", "ونص", "ونصف", "وربع", "وتلت", "half", "quarter"]
    static let ordinals: Set<String> = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth"]
    static let yearWords: Set<String> = ["سنه", "عام", "لسنه", "لعام", "بسنه"]
    private static let countedScales: Set<String> = ["الفا", "مليونا", "مليارا", "مليونان", "الفان", "الف", "الاف", "مليون", "مليار", "ملايين"]
    private static let alternatives: Set<String> = ["or", "to", "and", "او", "الي", "لحد", "لغايه", "ولا", "ل"]
    private static let praise: Set<String> = ["شكر", "مبروك", "سلامه", "تحيه", "سلام", "حمدلله", "بركه", "داهيه", "thanks", "apologies"]
    private static let vague: Set<String> = ["كام", "كذا", "كم", "بضع", "بضعه", "few", "several", "couple", "many"]
    private static let water: Set<String> = [
        "ازازه", "ازازتين", "زجاجه", "كوبايه", "كوبايتين", "كوب", "كبايه", "جركن", "شويه", "شرب", "شربت", "اشرب", "بشرب", "يشرب", "نشرب", "بيشرب", "تشرب", "جردل",
    ]
    private static let dead: Set<String> = ["ناس", "الناس", "كلهم", "كانوا", "كنا", "هم", "هما", "لقوهم", "احنا"]
    private static let yearCues: Set<String> = [
        "in", "since", "year", "of", "until", "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
    ]
    private static let starters = Set(
        [SpokenNumbers.units, SpokenNumbers.teens, SpokenNumbers.tens, SpokenNumbers.hundreds, SpokenNumbers.englishUnits, SpokenNumbers.englishTens]
            .flatMap(\.keys)
    ).union(Amount.scales.keys).flatMap { word in ([""] + SpokenNumbers.prefixes).map { $0 + word } }.reduce(into: Set<String>()) { $0.insert($1) }
}

struct SpokenLine {
    let text: String
    let tokens: [SpokenNumbers.Token]
    let words: [String]

    init(_ text: String) {
        self.text = text
        tokens = SpokenNumbers.tokens(of: text)
        words = tokens.map(\.word)
    }

    func raw(_ index: Int) -> Substring {
        text[tokens[index].range]
    }

    func gap(before index: Int) -> Substring {
        text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound]
    }

    func touches(_ index: Int) -> Bool {
        index > 0 && index < tokens.count && SpokenNumbers.touch(index - 1, tokens, text)
    }

    func follower(_ index: Int) -> String? {
        touches(index) ? words[index] : nil
    }

    func onlyComma(before index: Int) -> Bool {
        let gap = gap(before: index).filter { !$0.isWhitespace }
        return gap == "," || gap == "،"
    }

    func standsAlone(from start: Int, to end: Int) -> Bool {
        let lower = tokens[start].range.lowerBound
        let upper = tokens[end - 1].range.upperBound
        if lower > text.startIndex {
            let before = text[text.index(before: lower)]
            guard before.isWhitespace || "([{\"“«‹،,؛;:!?؟…—".contains(before) else { return false }
        }
        guard upper < text.endIndex else { return true }
        let after = text[upper]
        let next = text.index(after: upper)
        if ".:,".contains(after), next < text.endIndex, text[next].isLetter || text[next].isNumber { return false }
        return after.isWhitespace || ".,،؛;:!?؟…)]}\"”»›%—".contains(after)
    }

    func runAfterPoint(at index: Int) -> NumberRun? {
        guard let word = follower(index), SpokenNumbers.joiners.contains(word), touches(index + 1) else { return nil }
        return NumberRun(at: index + 1, in: self)
    }

    func hasFraction(at index: Int) -> Bool {
        guard let word = follower(index) else { return false }
        if word == "الا" || word.hasPrefix("و") && SpokenAmounts.fractions.contains(word) { return true }
        guard word == "و" || word == "and", let next = follower(index + 1) else { return false }
        if SpokenAmounts.fractions.contains(next) { return true }
        return ["a", "one"].contains(next) && follower(index + 2).map(SpokenAmounts.fractions.contains) == true
    }

    func isNameLike(_ index: Int) -> Bool {
        guard raw(index).first?.isUppercase == true, index > 0 else { return false }
        return !gap(before: index).contains { ".!?؟…\n:".contains($0) }
    }
}

struct NumberRun {
    struct Item {
        let word: String
        let index: Int
        let isJoined: Bool
    }

    let start: Int
    let items: [Item]
    let next: Int
    let prefix: String

    init?(at index: Int, in line: SpokenLine) {
        start = index
        var position = index
        var items: [Item] = []
        if line.words[index] == "a", let next = line.follower(index + 1), ["hundred", "thousand", "million", "billion"].contains(next) {
            prefix = ""
            position += 1
            items.append(Item(word: next, index: position, isJoined: false))
        } else if Self.isPart(index, in: line) {
            prefix = ""
            items.append(Item(word: line.words[index], index: index, isJoined: false))
        } else if line.words[index] != "وست" || !line.raw(index).contains("ط"), let found = Self.prefixed(line.words[index]) {
            prefix = found.prefix
            items.append(Item(word: found.word, index: index, isJoined: false))
        } else {
            return nil
        }
        position += 1
        while position < line.words.count, line.touches(position) || line.gap(before: position) == "-" {
            let word = line.words[position]
            if Self.isPart(position, in: line) {
                items.append(Item(word: word, index: position, isJoined: false))
            } else if word.hasPrefix("و"), Self.parts.contains(String(word.dropFirst())) {
                items.append(Item(word: String(word.dropFirst()), index: position, isJoined: true))
            } else if word == "و" || word == "and" && Amount.scales[items[items.count - 1].word] != nil, line.touches(position + 1), Self.isPart(position + 1, in: line) {
                position += 1
                items.append(Item(word: line.words[position], index: position, isJoined: true))
            } else {
                break
            }
            position += 1
        }
        self.items = items
        next = position
    }

    var isEnglish: Bool { items.contains { $0.word.first?.isASCII == true && $0.word.first?.isLetter == true } }
    var hasZero: Bool { items.contains { SpokenNumbers.units[$0.word] == 0 || SpokenNumbers.englishUnits[$0.word] == 0 || $0.word == "0" } }
    var mayShareScale: Bool { items.dropFirst().contains { Amount.scales[$0.word] != nil } }
    var hasMagnitude: Bool { items.contains { Amount.scales[$0.word] != nil || SpokenNumbers.hundreds[$0.word] != nil } }

    private static func isPart(_ index: Int, in line: SpokenLine) -> Bool {
        let word = line.words[index]
        if word.first?.isNumber == true { return true }
        return parts.contains(word) && !line.raw(index).hasPrefix("آلف")
    }

    private static func prefixed(_ word: String) -> (prefix: String, word: String)? {
        for prefix in SpokenNumbers.prefixes where word.hasPrefix(prefix) {
            let bare = String(word.dropFirst(prefix.count))
            guard parts.contains(bare), bare.first?.isASCII == false else { continue }
            let isDefinite = prefix.hasSuffix("ال") || prefix == "لل"
            return isDefinite && definiteWords.contains(bare) ? nil : (prefix, bare)
        }
        return nil
    }

    private static let definiteWords: Set<String> = ["احد", "اتنين", "تلات", "اربع", "خمس", "ست", "سبع", "تمن", "تمان", "تسع", "عشر", "تلت", "ميه", "مايه", "ميت", "الاف", "ملايين"]
    static let parts = Set(
        [SpokenNumbers.units, SpokenNumbers.teens, SpokenNumbers.tens, SpokenNumbers.hundreds, SpokenNumbers.englishUnits, SpokenNumbers.englishTens]
            .flatMap(\.keys)
    ).union(Amount.scales.keys).union(Amount.packedThousands.keys)
}

struct Amount {
    private(set) var value = 0
    private(set) var digits = ""
    private(set) var isRoundWord = false
    private(set) var isMagnitude = false
    private(set) var keepsScale = false
    private(set) var isYear = false
    private(set) var isPlainPair = false

    var startsWithScale: Bool { Self.scales[items[0].word] != nil || SpokenNumbers.hundreds[items[0].word] != nil }
    var isRoundTens: Bool { value < 100 && value % 10 == 0 }

    private let items: [NumberRun.Item]
    private var position = 0

    init?(_ items: [NumberRun.Item]) {
        self.items = items
        let words = items.map(\.word)
        guard !words.contains(where: { $0.first?.isNumber == true }), !["تلت", "ربع", "تمن"].contains(words[0]) else { return nil }
        let latin = words.filter { $0.first?.isASCII == true }.count
        guard latin == 0 || latin == words.count else { return nil }
        isRoundWord = words.count == 1 && Self.roundWords.contains(words[0]) || words.count == 2 && words[0] == "one" && Self.scales[words[1]] != nil
        isMagnitude = isRoundWord || words.count == 1 && ["ميتين", "ميتان", "الفين", "الفان", "مليونين", "مليونان", "ستين", "ستون"].contains(words[0])
            || words.count == 2 && words.allSatisfy(Self.roundWords.contains) && !items[1].isJoined && Self.scales[words[1]] != nil
        if let year = year(words) {
            value = year
            digits = String(year)
            isYear = latin > 0
            return
        }
        guard read() else { return nil }
        if digits.isEmpty { digits = String(value) }
        isPlainPair = value < 20 && words.count == 2
    }

    private func year(_ words: [String]) -> Int? {
        guard words.count == 2 || words.count == 3, let century = SpokenNumbers.teens[words[0]] ?? SpokenNumbers.englishTens[words[0]], century == 19 || century == 20,
              words[0].first?.isASCII == true else { return nil }
        if let ten = SpokenNumbers.teens[words[1]] { return words.count == 2 ? century * 100 + ten : nil }
        guard let ten = SpokenNumbers.englishTens[words[1]] else { return nil }
        guard words.count == 3 else { return century * 100 + ten }
        return SpokenNumbers.englishUnits[words[2]].flatMap { $0 > 0 ? century * 100 + ten + $0 : nil }
    }

    private mutating func read() -> Bool {
        let first = items[0].word
        if first == "مليون" || first == "مليونين" || first == "مليونان" {
            position = 1
            return addThousands(to: first == "مليون" ? 1 : 2)
        }
        if let many = belowThousand(), position < items.count, !items[position].isJoined, let scale = Self.scales[items[position].word], scale >= 1_000_000 {
            guard !(many > 10 && items[position].word == "ملايين") else { return false }
            position += 1
            if position < items.count { return scale == 1_000_000 && addThousands(to: many) }
            value = many * scale
            digits = "\(many) \(items[position - 1].word)"
            keepsScale = true
            return true
        }
        position = 0
        guard let number = belowMillion() else { return false }
        value = number
        return position == items.count
    }

    private mutating func addThousands(to millions: Int) -> Bool {
        guard position < items.count else {
            value = millions * 1_000_000
            digits = "\(millions) مليون"
            keepsScale = true
            return isMagnitude
        }
        guard let rest = belowMillion(), rest >= 1000, position == items.count else { return false }
        value = millions * 1_000_000 + rest
        return true
    }

    private mutating func belowMillion() -> Int? {
        guard position < items.count else { return nil }
        let start = position
        let word = items[position].word
        var thousands: Int?
        if word == "الف" || word == "الفين" || word == "الفان" {
            thousands = word == "الف" ? 1 : 2
            position += 1
        } else if let packed = Self.packedThousands[word] {
            thousands = packed
            position += 1
        } else if word == "thousand", position == 0 {
            thousands = 1
            position += 1
        } else if word == "ميت", peek() == "الف" {
            thousands = 100
            position += 2
        } else if let many = belowThousand() {
            guard position < items.count, !items[position].isJoined else { return many }
            switch items[position].word {
            case "الف": thousands = many > 10 ? many : nil
            case "الاف", "تلاف": thousands = (3...10).contains(many) ? many : nil
            case "thousand": thousands = many
            default: return many
            }
            if thousands == nil { return nil }
            position += 1
        }
        guard let thousands else {
            position = start
            return nil
        }
        guard position < items.count else { return thousands * 1000 }
        let isJoined = items[position].isJoined
        if !isJoined, position == items.count - 1, items[position].word == "واحد" { return nil }
        guard let rest = belowThousand(), !(isJoined && rest >= 100 && items[0].word.first?.isASCII == true) else { return nil }
        return thousands * 1000 + rest
    }

    private mutating func belowThousand() -> Int? {
        guard position < items.count else { return nil }
        let word = items[position].word
        var hundreds: Int?
        if let value = SpokenNumbers.hundreds[word] {
            hundreds = value
            position += 1
        } else if word == "hundred", position == 0 {
            hundreds = 100
            position += 1
        } else if let unit = SpokenNumbers.units[word], (3...9).contains(unit), !word.hasSuffix("ه"), !["تلت", "تمن"].contains(word), let next = peek(), ["ميه", "مايه"].contains(next) {
            hundreds = unit * 100
            position += 2
        } else {
            let start = position
            guard let small = belowHundred() else { return nil }
            guard position < items.count, items[position].word == "hundred" else { return small }
            guard (1...9).contains(small) || start == 0 && small > 10 && small % 10 > 0 else { return nil }
            hundreds = small * 100
            position += 1
        }
        guard let hundreds else { return nil }
        let start = position
        if position < items.count, let rest = belowHundred(), rest > 0 {
            if rest == 1, position == items.count, !items[position - 1].isJoined, items[position - 1].word == "واحد" { return nil }
            if position == items.count || (Self.scales[items[position].word] ?? 0) >= 1000 { return hundreds + rest }
            return nil
        }
        position = start
        return hundreds
    }

    private mutating func belowHundred() -> Int? {
        guard position < items.count else { return nil }
        let word = items[position].word
        if let value = SpokenNumbers.teens[word] ?? SpokenNumbers.tens[word] {
            position += 1
            return value
        }
        if let ten = SpokenNumbers.englishTens[word] {
            position += 1
            guard let next = peek(0), let unit = SpokenNumbers.englishUnits[next], unit > 0 else { return ten }
            position += 1
            return ten + unit
        }
        if let value = SpokenNumbers.englishUnits[word] {
            position += 1
            return value
        }
        guard let value = SpokenNumbers.units[word] else { return nil }
        position += 1
        if (1...9).contains(value), position < items.count {
            let next = items[position]
            if !next.isJoined, next.word == "عشر" || next.word == "عشره" {
                guard ["اتنا", "اتني", "احد", "احدي"].contains(word) || word == "واحد" && next.word == "عشر" || word.hasSuffix("ه") != next.word.hasSuffix("ه") else { return nil }
                position += 1
                return value + 10
            }
            if next.isJoined, let ten = SpokenNumbers.tens[next.word] {
                guard !["ست", "تلت", "تمن"].contains(word) else { return nil }
                position += 1
                return value + ten
            }
        }
        return ["اتنا", "اتني", "احد", "احدي"].contains(word) ? nil : value
    }

    private func peek(_ offset: Int = 1) -> String? {
        let index = position + offset
        return index < items.count && !items[index].isJoined ? items[index].word : nil
    }

    static let scales: [String: Int] = [
        "الف": 1000, "الفين": 1000, "الفان": 1000, "الاف": 1000, "تلاف": 1000, "مليون": 1_000_000, "مليونين": 1_000_000, "مليونان": 1_000_000, "ملايين": 1_000_000, "مليار": 1_000_000_000,
        "ميت": 100, "hundred": 100, "thousand": 1000, "million": 1_000_000, "billion": 1_000_000_000,
    ]

    static let packedThousands: [String: Int] = [
        "تلاتلاف": 3, "تلتلاف": 3, "اربعتلاف": 4, "خمستلاف": 5, "ستلاف": 6, "ستتلاف": 6, "سبعتلاف": 7, "تمنتلاف": 8, "تسعتلاف": 9,
        "عشرتلاف": 10,
    ]

    private static let roundWords: Set<String> = ["ميه", "مايه", "ميت", "الف", "مليون", "مليار", "hundred", "thousand", "million", "billion"]
}
