public enum LetterShare {
    public static let bars = 5

    public static func arabicBars(in text: String) -> Int? {
        let letters = TextRules.letterCounts(text)
        let all = letters.arabic + letters.english
        guard all > 0 else { return nil }
        let share = Int((Double(bars * letters.arabic) / Double(all)).rounded())
        return letters.arabic > 0 && letters.english > 0 ? min(bars - 1, max(1, share)) : share
    }
}
