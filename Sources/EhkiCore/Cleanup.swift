import Foundation

public struct Cleanup: Sendable {
    private let words: WordList

    public init(words: WordList) {
        self.words = words
    }

    public func clean(_ transcript: String) -> String {
        var text = transcript
        for (pattern, template) in Self.before {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        text = words.apply(to: SpokenNumbers.joined(in: text))
        for (pattern, template) in Self.after {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let start = #"(?<![\p{L}\p{M}\p{N}_])"#
    private static let end = #"(?![\p{L}\p{M}\p{N}_])"#

    private static let before: [(String, String)] = [
        (start + "(?:[اأإآ]*م{3,}|[اأإآ]{2,}|[Uu]h+m*|[Uu]m+|[Hh]mm+)" + end + "[،,.…]*", ""),
        (start + "(أنا|انا|في|على|اللي|the|to|I|a)(?:\\s+\\1)+" + end, "$1"),
    ]

    private static let after: [(String, String)] = [
        (start + "((?:و|ف)?(?:بال|لل|كال|ال))ـ?\\s*(?=[A-Za-z])", "$1ـ "),
        (start + "((?:و|ف)?[بل])ـ?(?=[A-Za-z])", "$1ـ "),
        (start + "و(?=[A-Za-z])", "و "),
        ("[ \\t]{2,}", " "),
        ("[ \\t]+(?=[،,؟?!؛]|\\.(?![A-Za-z0-9_]))", ""),
        ("^(?:[\\s،,؛]|\\.(?![A-Za-z0-9_])|(?<=\\.)\\.)+", ""),
    ]
}
