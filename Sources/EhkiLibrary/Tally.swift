import Foundation

public struct Tally: Equatable, Sendable {
    public let date: Date
    public let words: Int
    public let spokenWords: Int
    public let arabicLetters: Int
    public let englishLetters: Int
    public let appName: String?
    public let appBundleID: String?
    public let speakingTime: TimeInterval?
    public let waitingTime: TimeInterval?

    public init(_ dictation: Dictation) {
        let letters = TextRules.letterCounts(dictation.text)
        date = dictation.date
        words = TextRules.wordCount(dictation.text)
        spokenWords = dictation.spoken.map(TextRules.wordCount) ?? words
        arabicLetters = letters.arabic
        englishLetters = letters.english
        appName = dictation.appName
        appBundleID = dictation.appBundleID
        speakingTime = dictation.speakingTime
        waitingTime = dictation.waitingTime
    }
}
