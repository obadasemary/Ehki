import Foundation

public struct WordFix: Sendable {
    public struct Token: Equatable, Identifiable, Sendable {
        public let id: Int
        public let range: Range<String.Index>
        public let text: String
        public var isJoiner: Bool { text.hasSuffix("ـ") }
    }

    public let text: String
    public let heard: String
    public let tokens: [Token]
    private let heardTokens: [Token]

    public init(text: String, heard: String) {
        self.text = text
        self.heard = heard
        tokens = Self.split(text)
        heardTokens = Self.split(heard)
    }

    public func selectedText(_ selection: ClosedRange<Int>) -> String {
        String(text[range(selection)])
    }

    public func heardAs(_ selection: ClosedRange<Int>, correction: String) -> String {
        let spoken = spoken(selection)
        guard keepsPrefix(correction) else { return spoken }
        return Self.withoutPrefix(spoken).word
    }

    public func written(_ correction: String) -> String {
        let correction = correction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = correction.firstMatch(of: /^(?:و|ف)?(?:بال|لل|كال|ال)ـ?\s*(?=[A-Za-z])/) else { return correction }
        return String(correction[match.range.upperBound...])
    }

    public func fixed(_ selection: ClosedRange<Int>, correction: String) -> String {
        let correction = correction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correction.isEmpty else { return text }
        var range = range(selection)
        var replacement = correction
        if keepsPrefix(correction), written(correction) == correction {
            let before = text[..<range.lowerBound]
            if before.hasSuffix("ـ ") || before.hasSuffix("ـ") {
                replacement = correction
            } else {
                let prefix = Self.withoutPrefix(String(text[range])).prefix
                if !prefix.isEmpty { replacement = prefix + "ـ " + correction }
            }
        } else if written(correction) != correction, let start = joinerStart(before: range.lowerBound) {
            range = start..<range.upperBound
        }
        return text.replacingCharacters(in: range, with: replacement)
    }

    private func keepsPrefix(_ correction: String) -> Bool {
        correction.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.contains {
            $0.isASCII && $0.properties.isAlphabetic
        }
    }

    private func joinerStart(before index: String.Index) -> String.Index? {
        text[..<index].firstMatch(of: /(?:و|ف)?(?:بال|لل|كال|ال|ب|ل)ـ\s*$/)?.range.lowerBound
    }

    private func range(_ selection: ClosedRange<Int>) -> Range<String.Index> {
        tokens[selection.lowerBound].range.lowerBound..<tokens[selection.upperBound].range.upperBound
    }

    private func spoken(_ selection: ClosedRange<Int>) -> String {
        let pairs = matches()
        let words = spoken(selection, pairs: pairs)
        let previous = selection.lowerBound - 1
        guard previous >= 0, pairs[previous] == nil, pairs[selection.lowerBound] == nil else { return words }
        let joined = tokens[previous].text.replacing("ـ", with: "")
        guard joined == "و" || tokens[previous].isJoiner, words.hasPrefix(joined), words.count > joined.count else { return words }
        return String(words.dropFirst(joined.count))
    }

    private func spoken(_ selection: ClosedRange<Int>, pairs: [Int: Int]) -> String {
        if selection.allSatisfy({ pairs[$0] != nil }) { return selectedText(selection) }
        let before = tokens.indices.last { $0 < selection.lowerBound && pairs[$0] != nil }
        let after = tokens.indices.first { $0 > selection.upperBound && pairs[$0] != nil }
        let start = before.flatMap { pairs[$0] }.map { $0 + 1 } ?? 0
        let end = after.flatMap { pairs[$0] } ?? heardTokens.count
        let clicked = selection.count
        let between = (before.map { $0 + 1 } ?? 0)..<(after ?? tokens.count)
        let isLink = { (index: Int) in tokens[index].isJoiner || tokens[index].text == "و" }
        let others = between.filter { !selection.contains($0) && !isLink($0) }
        guard start < end else { return selectedText(selection) }
        if others.isEmpty {
            return String(heard[heardTokens[start].range.lowerBound..<heardTokens[end - 1].range.upperBound])
        }
        let written = between.filter { !isLink($0) }
        guard written.count == end - start, let offset = written.firstIndex(of: selection.lowerBound) else { return selectedText(selection) }
        let first = start + offset
        let last = min(first + clicked - 1, end - 1)
        return String(heard[heardTokens[first].range.lowerBound..<heardTokens[last].range.upperBound])
    }

    private func matches() -> [Int: Int] {
        let a = tokens.map(\.text)
        let b = heardTokens.map(\.text)
        guard a.count * b.count <= 4_000_000 else { return Dictionary(uniqueKeysWithValues: a.indices.map { ($0, $0) }) }
        var lengths = [[Int32]](repeating: [Int32](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in a.indices.reversed() {
            for j in b.indices.reversed() {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [Int: Int] = [:]
        var i = 0
        var j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                pairs[i] = j
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }

    private static func split(_ text: String) -> [Token] {
        text.matches(of: /[\p{L}\p{M}\p{N}_]+(?:['’.+#\-][\p{L}\p{M}\p{N}_]+)*/).enumerated().map { index, match in
            Token(id: index, range: match.range, text: String(match.output))
        }
    }

    static func withoutPrefix(_ word: String) -> (prefix: String, word: String) {
        guard let match = word.firstMatch(of: /^(?:و|ف)?(?:بال|لل|كال|ال)/) else { return ("", word) }
        let rest = word[match.range.upperBound...]
        guard rest.count >= 3 else { return ("", word) }
        return (String(word[match.range]), String(rest))
    }
}
