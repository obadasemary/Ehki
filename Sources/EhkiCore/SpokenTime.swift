import Foundation

enum SpokenTime {
    typealias Reading = (change: SpokenAmounts.Change?, next: Int)

    static func hasCue(_ word: String) -> Bool {
        cues.contains(word) || ["clock", "past", "quarter", "am", "pm", "m", "at"].contains(word)
    }

    static func read(at index: Int, in line: SpokenLine) -> Reading? {
        line.words[index].first?.isASCII == true ? english(at: index, in: line) : arabic(at: index, in: line)
    }

    private static func arabic(at index: Int, in line: SpokenLine) -> Reading? {
        var start = index
        var hasCue = false
        if cues.contains(line.words[index]) {
            hasCue = true
            start += 1
            if let word = line.follower(start), fillers.contains(word) { start += 1 }
            guard line.touches(start) else { return nil }
        }
        if hasCue, let hour = ordinalHour(at: start, in: line), let minutes = minutes(at: hour.next, in: line, isFormal: true) {
            return reading(hour: hour.value, prefix: "", minutes: minutes, from: start, in: line)
        }
        guard let hour = hour(at: start, in: line, mayHavePrefix: !hasCue) else { return nil }
        let end = endOfNumbers(after: hour.next, in: line)
        guard let minutes = minutes(at: hour.next, in: line, isFormal: false) else {
            guard hasCue else { return nil }
            guard end == hour.next, !line.hasFraction(at: end), !isAlternative(at: end, in: line), line.standsAlone(from: start, to: end), line.words[start] != "واحد" else {
                return (nil, end)
            }
            return (change(String(hour.value), from: start, to: end, in: line), end)
        }
        let after = line.follower(minutes.next)
        let isClear = hasCue || minutes.isOnlyTime || after.map(dayParts.contains) == true && minutes.isFraction
        guard isClear else { return nil }
        if !hasCue, line.touches(start), SpokenAmounts.fractions.contains(line.words[start - 1]) || NumberRun(at: start - 1, in: line) != nil { return nil }
        return reading(hour: hour.value, prefix: hour.prefix, minutes: minutes, from: start, in: line)
    }

    private static func reading(hour: Int, prefix: String, minutes: Minutes, from start: Int, in line: SpokenLine) -> Reading? {
        let after = line.follower(minutes.next)
        let end = endOfNumbers(after: minutes.next, in: line)
        guard end == minutes.next, !line.hasFraction(at: end), line.standsAlone(from: start, to: end), after.map(units.contains) != true,
              !minutes.needsEnd || after == nil || tails.contains(after!) || dayParts.contains(after!) else { return (nil, max(end, minutes.next)) }
        let total = (hour * 60 + minutes.value + 720 - 60) % 720 + 60
        return (change(SpokenNumbers.written(prefix) + clock(total / 60, total % 60), from: start, to: end, in: line), end)
    }

    private struct Minutes {
        var value: Int
        var next: Int
        var needsEnd = false
        var isOnlyTime = false
        var isFraction = false
    }

    private static func minutes(at index: Int, in line: SpokenLine, isFormal: Bool) -> Minutes? {
        guard let first = step(at: index, in: line, isFormal: isFormal) else { return nil }
        guard first.isFraction, first.value == 30, let second = step(at: first.next, in: line, isFormal: isFormal), abs(second.value) == 5 else { return first }
        return Minutes(value: 30 + second.value, next: second.next, needsEnd: second.needsEnd, isOnlyTime: second.value < 0, isFraction: true)
    }

    private static func step(at index: Int, in line: SpokenLine, isFormal: Bool) -> Minutes? {
        guard var word = line.follower(index) else { return nil }
        var next = index + 1
        let isLess = word == "الا"
        if isLess || word == "و" {
            guard let following = line.follower(next) else { return nil }
            word = following
            next += 1
        } else {
            guard word.hasPrefix("و"), word != "واحد" else { return nil }
            word = String(word.dropFirst())
        }
        if isFormal, !isLess {
            guard word.hasPrefix("ال") else { return nil }
            word = String(word.dropFirst(2))
        }
        if let value = ["نص": 30, "نصف": 30, "ربع": 15, "ربعا": 15, "تلت": 20, "تلتا": 20][word], !(isLess && value == 30) {
            return Minutes(value: isLess ? -value : value, next: next, isFraction: true)
        }
        guard !isFormal else { return nil }
        var value = SpokenNumbers.units[word] ?? SpokenNumbers.teens[word] ?? SpokenNumbers.tens[word] ?? 0
        if (1...9).contains(value), let joined = line.follower(next) {
            if joined.hasPrefix("و"), let ten = SpokenNumbers.tens[String(joined.dropFirst())] {
                value += ten
                next += 1
            } else if joined == "و", let ten = line.follower(next + 1).flatMap({ SpokenNumbers.tens[$0] }) {
                value += ten
                next += 2
            }
        }
        guard (1...59).contains(value) else { return nil }
        if let unit = line.follower(next), ["دقيقه", "دقايق"].contains(unit) {
            return Minutes(value: isLess ? -value : value, next: next + 1)
        }
        guard ["خمسه", "عشره"].contains(word), value == 5 || value == 10 else { return nil }
        return Minutes(value: isLess ? -value : value, next: next, needsEnd: true)
    }

    private static func hour(at index: Int, in line: SpokenLine, mayHavePrefix: Bool) -> (value: Int, prefix: String, next: Int)? {
        let word = line.words[index]
        for prefix in mayHavePrefix ? ["", "و", "ل", "ب"] : [""] where word.hasPrefix(prefix) {
            let bare = String(word.dropFirst(prefix.count))
            if let value = hours[bare] {
                if value < 3 || ["احد", "احدي"].contains(bare), let next = line.follower(index + 1), next == "عشر" || next == "عشره" { return (value + 10, prefix, index + 2) }
                return ["احد", "احدي", "اتنا", "اتني"].contains(bare) ? nil : (value, prefix, index + 1)
            }
        }
        return nil
    }

    private static func ordinalHour(at index: Int, in line: SpokenLine) -> (value: Int, next: Int)? {
        if let next = line.follower(index + 1), next == "عشره" {
            if line.words[index] == "الحاديه" { return (11, index + 2) }
            if line.words[index] == "التانيه" { return (12, index + 2) }
        }
        return ordinalHours[line.words[index]].map { ($0, index + 1) }
    }

    private static func endOfNumbers(after index: Int, in line: SpokenLine) -> Int {
        guard index < line.words.count, line.touches(index) else { return index }
        if line.words[index] == "و", line.touches(index + 1), let run = NumberRun(at: index + 1, in: line) { return run.next }
        guard let run = NumberRun(at: index, in: line), run.prefix.isEmpty || run.prefix == "و" else { return index }
        return run.next
    }

    private static func isAlternative(at index: Int, in line: SpokenLine) -> Bool {
        guard let word = line.follower(index) else { return false }
        if ["او", "ولا", "لحد", "لغايه", "or", "to"].contains(word), line.touches(index + 1), let run = NumberRun(at: index + 1, in: line) {
            return Amount(run.items).map { $0.value <= 12 } ?? true
        }
        return NumberRun(at: index, in: line).map { $0.prefix == "ل" } ?? false
    }

    private static func english(at index: Int, in line: SpokenLine) -> Reading? {
        let word = line.words[index]
        if let hour = englishHours[word] {
            if line.follower(index + 1) == "o", index + 2 < line.words.count, line.words[index + 2] == "clock", ["'", "’"].contains(line.gap(before: index + 2)) {
                guard line.standsAlone(from: index, to: index + 1), !isCounted(before: index, in: line) else { return nil }
                return (change(String(hour), from: index, to: index + 1, in: line), index + 3)
            }
            if let minutes = englishMinutes(at: index + 1, in: line), !isCounted(before: index, in: line) {
                let isHalfDay = halfDay(at: minutes.next, in: line)
                let isAt = index > 0 && line.touches(index) && line.words[index - 1] == "at" && line.follower(minutes.next).map(englishTails.contains) == true
                guard isHalfDay || isAt, line.standsAlone(from: index, to: minutes.next) else { return nil }
                return (change(clock(hour, minutes.value), from: index, to: minutes.next, in: line), minutes.next)
            }
            if halfDay(at: index + 1, in: line), !(line.words[index + 1] == "am" && (hour == 1 || line.follower(index + 2) == "i")), !isCounted(before: index, in: line), line.standsAlone(from: index, to: index + 1) {
                return (change(String(hour), from: index, to: index + 1, in: line), index + 1)
            }
        }
        var position = index
        if word == "a", line.follower(index + 1) == "quarter" { position += 1 }
        guard let lead = line.words[position] == "half" ? (value: 30, next: position + 1) : line.words[position] == "quarter" ? (value: 15, next: position + 1) : englishMinutes(at: position, in: line),
              !isCounted(before: index, in: line) else { return nil }
        var next = lead.next
        if line.follower(next) == "minutes" { next += 1 }
        guard let link = line.follower(next), link == "past" || link == "to" && lead.value == 15, let hour = line.follower(next + 1).flatMap({ englishHours[$0] }) else { return nil }
        let end = next + 2
        let after = line.follower(end)
        guard line.standsAlone(from: index, to: end), after == nil || englishTails.contains(after!) || lead.value == 30 && NumberRun(at: end, in: line) == nil else { return (nil, end) }
        if line.touches(index), line.words[index - 1] == "from" { return (nil, end) }
        let total = (hour * 60 + (link == "to" ? -lead.value : lead.value) + 660) % 720 + 60
        return (change(clock(total / 60, total % 60), from: index, to: end, in: line), end)
    }

    private static func englishMinutes(at index: Int, in line: SpokenLine) -> (value: Int, next: Int)? {
        guard index < line.words.count else { return nil }
        let word = line.words[index]
        if word == "oh", let unit = line.follower(index + 1).flatMap({ SpokenNumbers.englishUnits[$0] }), unit > 0 { return (unit, index + 2) }
        if let teen = SpokenNumbers.teens[word] { return (teen, index + 1) }
        if word == "five" { return (5, index + 1) }
        guard let ten = SpokenNumbers.englishTens[word], ten < 60 else { return nil }
        guard index + 1 < line.words.count, line.touches(index + 1) || line.gap(before: index + 1) == "-",
              let unit = SpokenNumbers.englishUnits[line.words[index + 1]], unit > 0 else { return (ten, index + 1) }
        return (ten + unit, index + 2)
    }

    private static func halfDay(at index: Int, in line: SpokenLine) -> Bool {
        guard let word = line.follower(index) else { return false }
        if word == "am" || word == "pm" { return true }
        return (word == "a" || word == "p") && index + 1 < line.words.count && line.words[index + 1] == "m" && line.gap(before: index + 1) == "."
    }

    private static func isCounted(before index: Int, in line: SpokenLine) -> Bool {
        guard index > 0, line.touches(index) || line.gap(before: index) == "-" else { return false }
        return NumberRun(at: index - 1, in: line) != nil || ["point", "dot", "and"].contains(line.words[index - 1]) && index > 1 && NumberRun(at: index - 2, in: line) != nil
    }

    private static func clock(_ hour: Int, _ minute: Int) -> String {
        "\(hour):\(minute < 10 ? "0" : "")\(minute)"
    }

    private static func change(_ written: String, from start: Int, to end: Int, in line: SpokenLine) -> SpokenAmounts.Change {
        SpokenAmounts.Change(range: line.tokens[start].range.lowerBound..<line.tokens[end - 1].range.upperBound, text: written)
    }

    private static let cues: Set<String> = ["الساعه", "والساعه", "للساعه", "بالساعه", "عالساعه", "فالساعه"]
    private static let fillers: Set<String> = ["حوالي", "تقريبا", "دلوقتي", "دلوقت", "كانت", "بقت", "الان"]
    private static let units: Set<String> = ["ساعه", "ساعات", "مليون", "الف", "كيلو", "يوم", "شهر", "سنه", "متر", "جنيه"]
    private static let dayParts: Set<String> = [
        "الصبح", "الضهر", "العصر", "المغرب", "العشا", "الفجر", "بالليل", "بليل", "مساء", "صباحا", "ضهرا", "ظهرا", "عصرا", "فجرا", "ليلا", "المسا",
    ]
    private static let tails: Set<String> = [
        "بالظبت", "بالضبت", "تقريبا", "بكره", "النهارده", "امبارح", "يوم", "كل", "في", "علي", "عشان", "علشان", "لحد", "لغايه", "كده", "بس", "ان", "قبل", "بعد", "مع", "من", "مش", "لو",
    ]
    private static let englishTails: Set<String> = [
        "am", "pm", "a", "p", "in", "on", "at", "today", "tomorrow", "tonight", "sharp", "this", "every", "and", "but", "so", "or", "because", "when", "exactly",
    ]
    private static let hours: [String: Int] = [
        "واحده": 1, "واحد": 1, "احد": 1, "احدي": 1, "اتنين": 2, "اتنان": 2, "اتنا": 2, "اتني": 2, "تلاته": 3, "اربعه": 4, "خمسه": 5, "سته": 6, "سبعه": 7,
        "تمانيه": 8, "تمنيه": 8, "تسعه": 9, "عشره": 10, "حداشر": 11, "احداشر": 11, "اتناشر": 12,
    ]
    private static let ordinalHours: [String: Int] = [
        "الواحده": 1, "التانيه": 2, "التالته": 3, "الرابعه": 4, "الخامسه": 5, "السادسه": 6, "السابعه": 7, "التامنه": 8, "التاسعه": 9, "العاشره": 10,
    ]
    private static let englishHours: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
    ]
}
