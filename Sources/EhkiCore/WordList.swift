import Foundation

public struct Word: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var written: String
    public var heard: [String]

    public init(id: UUID = UUID(), written: String, heard: [String]) {
        self.id = id
        self.written = written
        self.heard = heard
    }
}

public struct WordList: Sendable {
    private struct Rule: @unchecked Sendable {
        let pattern: NSRegularExpression
        let written: String
        let isLatin: Bool
    }

    private let heardRules: [Rule]
    private let caseRules: [Rule]
    private let ownPhrases: [Rule]

    public init(own: [Word], builtIn: [Word] = []) {
        var seen = Set<String>()
        var pairs: [(heard: String, written: String, isBuiltIn: Bool)] = []
        for (word, isBuiltIn) in own.map({ ($0, false) }) + builtIn.map({ ($0, true) }) {
            let written = word.written.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !written.isEmpty else { continue }
            for heard in word.heard {
                let heard = heard.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !heard.isEmpty, seen.insert(Self.key(heard)).inserted else { continue }
                pairs.append((heard, written, isBuiltIn))
            }
        }
        pairs.sort { $0.heard.count > $1.heard.count }
        heardRules = pairs.compactMap { pair in
            let isSpelledOut = pair.isBuiltIn && Self.isSpelledOut(pair.heard)
            return Self.rule(
                Self.start + (pair.isBuiltIn ? Self.notAnotherWord : "") + (isSpelledOut ? Self.notAfterALetter : "") + Self.prefixes
                    + Self.loosened(pair.heard) + Self.end + (isSpelledOut ? Self.notBeforeALetter : ""),
                written: pair.written
            )
        }
        ownPhrases = own.flatMap { [$0.written] + $0.heard }.compactMap { phrase in
            let phrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !phrase.isEmpty else { return nil }
            return Self.rule(Self.start + Self.prefixes + Self.loosened(phrase) + Self.end, written: phrase)
        }
        var written = Set<String>()
        caseRules = (own + builtIn).compactMap { word in
            let text = word.written.trimmingCharacters(in: .whitespacesAndNewlines)
            guard written.insert(text.lowercased()).inserted, text.contains(where: \.isUppercase) else { return nil }
            return Self.rule(#"(?<![A-Za-z0-9_]|[A-Za-z0-9_][./])()"# + NSRegularExpression.escapedPattern(for: text) + #"(?![A-Za-z0-9_]|[./][A-Za-z0-9_])"#, written: text)
        }
    }

    func places(in text: String) -> [Range<String.Index>] {
        ownPhrases.flatMap { $0.pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) }.compactMap { Range($0.range, in: text) }
    }

    public func apply(to text: String) -> String {
        var result = text
        for rule in heardRules {
            result = replace(rule, in: result)
        }
        guard text.unicodeScalars.contains(where: Script.isArabic) else { return result }
        for rule in caseRules {
            result = replace(rule, in: result)
        }
        return result
    }

    private func replace(_ rule: Rule, in text: String) -> String {
        var result = text
        let matches = rule.pattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches.reversed() {
            guard let whole = Range(match.range, in: text), let prefixRange = Range(match.range(at: 1), in: text) else { continue }
            let prefix = text[prefixRange]
            let joiner = prefix.isEmpty || !rule.isLatin ? "" : prefix == "و" ? " " : "ـ "
            result.replaceSubrange(whole, with: prefix + joiner + rule.written)
        }
        return result
    }

    private static let prefixes = "((?:و|ف)?(?:بال|لل|كال|ال|ب|ل)?)"
    private static let start = #"(?<![\p{L}\p{M}\p{N}_])"#
    private static let end = #"(?![\p{L}\p{M}\p{N}_])"#
    private static let notAnotherWord = "(?!(?:و|ف)?(?:" + BuiltInWords.otherWords.map(loosened).joined(separator: "|") + ")" + end + ")"
    private static let nextLetters = "(?:" + ["بي", "سي", "جي", "تي", "يو", "كيو", "اي", "اس", "اف", "اكس", "اتش"].map(loosened).joined(separator: "|") + ")"
    private static let lettersBefore = "(?:" + ["سي", "جي", "تي", "يو", "كيو", "اس", "اف", "اكس", "اتش"].joined(separator: "|") + ")"
    private static let notAfterALetter = "(?<!" + start + "(?:ال|بال|لل)?" + lettersBefore + #"\s)"#
    private static let notBeforeALetter = #"(?!\s"# + nextLetters + end + ")"

    private static func isSpelledOut(_ heard: String) -> Bool {
        let names = Set(BuiltInWords.letterNames.map(key))
        return heard.split(separator: " ").count > 1 && heard.split(separator: " ").allSatisfy { names.contains(key(String($0))) }
    }

    private static func rule(_ pattern: String, written: String) -> Rule? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        return Rule(pattern: regex, written: written, isLatin: written.unicodeScalars.first.map { !Script.isArabic($0) } ?? false)
    }

    static func key(_ text: String) -> String {
        loosened(text.lowercased())
    }

    private static func loosened(_ text: String) -> String {
        text.unicodeScalars.filter { !Script.isMark($0) }.map { scalar in
            switch scalar {
            case "ا", "أ", "إ", "آ": "[اأإآ]\(Script.marks)"
            case "ي", "ى": "[يى]\(Script.marks)"
            case "ه", "ة": "[هة]\(Script.marks)"
            case " ": #"\s+"#
            default: NSRegularExpression.escapedPattern(for: String(scalar)) + (Script.isArabic(scalar) ? Script.marks : "")
            }
        }.joined()
    }
}

enum Script {
    static let marks = "[\u{064B}-\u{0652}]*"

    static func isArabic(_ scalar: Unicode.Scalar) -> Bool {
        (0x0621...0x064A).contains(scalar.value)
    }

    static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        (0x064B...0x0652).contains(scalar.value)
    }
}
