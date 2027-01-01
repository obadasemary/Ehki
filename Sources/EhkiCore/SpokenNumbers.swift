import Foundation

enum SpokenNumbers {
    struct Token {
        let range: Range<String.Index>
        let word: String
    }

    private struct Number {
        let digits: String
        let next: Int
        var prefix = ""
    }

    static func joined(in text: String) -> String {
        let tokens = tokens(of: text)
        guard tokens.contains(where: { joiners.contains($0.word) }) else { return text }
        var result = ""
        var copied = text.startIndex
        var index = 0
        var last = 0
        while index < tokens.count {
            guard let found = sequence(at: index, after: last, in: tokens, of: text) else {
                index += 1
                continue
            }
            result += text[copied..<tokens[index].range.lowerBound]
            result += written(found.prefix) + found.digits
            index = found.next
            last = index
            copied = tokens[index - 1].range.upperBound
        }
        return result + text[copied...]
    }

    static func written(_ prefix: String) -> String {
        prefix.isEmpty ? "" : prefix == "و" ? "و " : prefix + "ـ "
    }

    private static func sequence(at index: Int, after last: Int, in tokens: [Token], of text: String) -> Number? {
        guard let first = number(at: index, in: tokens, of: text) ?? prefixedNumber(at: index, in: tokens, of: text) else { return nil }
        var parts = [first.digits]
        var next = first.next
        while next + 1 < tokens.count, joiners.contains(tokens[next].word), touch(next - 1, tokens, text), touch(next, tokens, text),
              let part = number(at: next + 1, in: tokens, of: text) {
            parts.append(part.digits)
            next = part.next
        }
        guard parts.count > 1, !isPartOfMore(from: index, to: next, after: last, in: tokens, of: text) else { return nil }
        if parts.count == 2, tokens[index].word == "one", tokens[index + 1].word == "point" {
            if index > 0, ["at", "make", "made", "making"].contains(tokens[index - 1].word) { return nil }
            if next < tokens.count, tokens[next].word == "of" { return nil }
        }
        return Number(digits: parts.joined(separator: "."), next: next, prefix: first.prefix)
    }

    private static func isPartOfMore(from index: Int, to next: Int, after last: Int, in tokens: [Token], of text: String) -> Bool {
        if next < tokens.count, touch(next - 1, tokens, text), number(at: next, in: tokens, of: text) != nil { return true }
        if index == last { return false }
        guard index > 0, touch(index - 1, tokens, text) else {
            return index > 0 && text[tokens[index - 1].range.upperBound..<tokens[index].range.lowerBound] == "."
        }
        let before = tokens[index - 1].word
        if before == "and", index > 1 { return scales.contains(tokens[index - 2].word) }
        return joiners.contains(before) || scales.contains(before) || number(at: index - 1, in: tokens, of: text) != nil
    }

    private static func prefixedNumber(at index: Int, in tokens: [Token], of text: String) -> Number? {
        for prefix in prefixes where tokens[index].word.hasPrefix(prefix) {
            var bare = tokens
            bare[index] = Token(range: tokens[index].range, word: String(tokens[index].word.dropFirst(prefix.count)))
            if var number = number(at: index, in: bare, of: text) {
                number.prefix = prefix
                return number
            }
        }
        return nil
    }

    private static func number(at index: Int, in tokens: [Token], of text: String) -> Number? {
        let word = tokens[index].word
        if word.first?.isNumber == true {
            return word.allSatisfy { $0.isNumber || $0 == "." } ? Number(digits: word, next: index + 1) : nil
        }
        guard let hundred = hundreds[word] else { return belowHundred(at: index, in: tokens, of: text).map { Number(digits: String($0.value), next: $0.next) } }
        var next = index + 1
        if next < tokens.count, touch(index, tokens, text) {
            var rest = tokens
            if tokens[next].word == "و", next + 1 < tokens.count, touch(next, tokens, text) {
                next += 1
            } else if units[tokens[next].word] == nil, tokens[next].word.hasPrefix("و") {
                rest[next] = Token(range: tokens[next].range, word: String(tokens[next].word.dropFirst()))
            }
            if let tail = belowHundred(at: next, in: rest, of: text) {
                return Number(digits: String(hundred + tail.value), next: tail.next)
            }
        }
        return Number(digits: String(hundred), next: index + 1)
    }

    private static func belowHundred(at index: Int, in tokens: [Token], of text: String) -> (value: Int, next: Int)? {
        let word = tokens[index].word
        if let value = teens[word] { return (value, index + 1) }
        let follower = index + 1 < tokens.count && touch(index, tokens, text, hyphen: true) ? tokens[index + 1].word : nil
        if let value = englishTens[word] {
            guard let follower, let unit = englishUnits[follower], unit > 0 else { return (value, index + 1) }
            return (value + unit, index + 2)
        }
        if let value = tens[word] { return (value, index + 1) }
        if let value = englishUnits[word] { return (value, index + 1) }
        guard let value = units[word] else { return nil }
        if let follower, (1...9).contains(value) {
            if follower == "عشر" || follower == "عشره" { return (value + 10, index + 2) }
            if follower.hasPrefix("و"), let more = tens[String(follower.dropFirst())] { return (value + more, index + 2) }
            if follower == "و", index + 2 < tokens.count, touch(index + 1, tokens, text), let more = tens[tokens[index + 2].word] {
                return (value + more, index + 3)
            }
        }
        return ["اتنا", "اتني", "احد", "احدي"].contains(word) ? nil : (value, index + 1)
    }

    static func touch(_ index: Int, _ tokens: [Token], _ text: String, hyphen: Bool = false) -> Bool {
        let gap = text[tokens[index].range.upperBound..<tokens[index + 1].range.lowerBound]
        return !gap.isEmpty && (gap.allSatisfy { $0 == " " || $0 == "\t" || $0 == "\u{00A0}" } || hyphen && gap == "-")
    }

    static func tokens(of text: String) -> [Token] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { Token(range: $0, word: plain(text[$0])) }
        }
    }

    private static func plain(_ word: Substring) -> String {
        var result = ""
        for scalar in word.lowercased().unicodeScalars where !Script.isMark(scalar) {
            if let digit = scalar.properties.numericType == .decimal ? scalar.properties.numericValue : nil {
                result += String(Int(digit))
            } else {
                result += letters[scalar] ?? String(scalar)
            }
        }
        return result
    }

    private static let pattern = try! NSRegularExpression(
        pattern: #"\p{Nd}+(?:\.\p{Nd}+)*(?![\p{L}\p{M}\p{N}_])|[\p{L}\p{M}\p{N}_]+"#
    )

    private static let letters: [Unicode.Scalar: String] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي", "ئ": "ي", "ث": "ت", "ط": "ت",
    ]

    static let prefixes = ["وال", "بال", "لل", "ال", "و", "ب", "ل"]

    static let joiners: Set<String> = ["نقته", "دوت", "بوينت", "point", "dot"]

    private static let scales: Set<String> = ["الف", "الفين", "الاف", "مليون", "مليار", "hundred", "thousand", "million", "billion"]

    static let units: [String: Int] = [
        "صفر": 0, "زيرو": 0, "واحد": 1, "احد": 1, "احدي": 1,
        "اتنين": 2, "اتنان": 2, "اتنا": 2, "اتني": 2, "تلاته": 3, "تلات": 3, "تلت": 3,
        "اربعه": 4, "اربع": 4, "خمسه": 5, "خمس": 5, "سته": 6, "ست": 6, "سبعه": 7, "سبع": 7,
        "تمانيه": 8, "تماني": 8, "تمنيه": 8, "تمان": 8, "تمن": 8, "تسعه": 9, "تسع": 9, "عشره": 10, "عشر": 10,
    ]

    static let teens: [String: Int] = [
        "حداشر": 11, "احداشر": 11, "اتناشر": 12, "تلتاشر": 13, "تلاتاشر": 13, "تلتتاشر": 13, "اربعتاشر": 14, "خمستاشر": 15,
        "ستاشر": 16, "ستتاشر": 16, "سبعتاشر": 17, "تمنتاشر": 18, "تمانتاشر": 18, "تسعتاشر": 19,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]

    static let tens: [String: Int] = [
        "عشرين": 20, "عشرون": 20, "تلاتين": 30, "تلاتون": 30, "اربعين": 40, "اربعون": 40, "خمسين": 50, "خمسون": 50,
        "ستين": 60, "ستون": 60, "سبعين": 70, "سبعون": 70, "تمانين": 80, "تمانون": 80, "تسعين": 90, "تسعون": 90,
    ]

    static let hundreds: [String: Int] = [
        "ميه": 100, "مايه": 100, "ميتين": 200, "ميتان": 200, "ميتي": 200, "ماتين": 200, "مايتي": 200, "مايتين": 200, "مايتان": 200, "تلتميه": 300, "تلاتميه": 300, "تلاتمايه": 300,
        "ربعميه": 400, "اربعميه": 400, "اربعمايه": 400, "خمسميه": 500, "خمسمايه": 500, "ستميه": 600, "ستمايه": 600,
        "سبعميه": 700, "سبعمايه": 700, "تمنميه": 800, "تمانميه": 800, "تمانمايه": 800, "تسعميه": 900, "تسعمايه": 900,
    ]

    static let englishUnits: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
    ]

    static let englishTens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]
}
