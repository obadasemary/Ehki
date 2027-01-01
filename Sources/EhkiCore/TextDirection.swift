public enum TextDirection: Sendable {
    case leftToRight
    case rightToLeft

    public init(of text: String) {
        var arabic = 0
        var latin = 0
        for word in text.split(whereSeparator: \.isWhitespace) {
            if word.unicodeScalars.contains(where: Script.isArabic) {
                arabic += 1
            } else if word.contains(where: \.isLetter) {
                latin += 1
            }
        }
        self = arabic > 0 && arabic * 3 >= latin ? .rightToLeft : .leftToRight
    }

    public static func isolated(_ text: String) -> String {
        (TextDirection(of: text) == .rightToLeft ? "\u{2067}" : "\u{2066}") + text + "\u{2069}"
    }
}
