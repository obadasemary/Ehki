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
    public let origin: Origin?
    public let dictations: Int
    public let measuredDictations: Int
    public let isWholeDay: Bool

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
        origin = dictation.origin
        dictations = 1
        measuredDictations = speakingTime != nil && waitingTime != nil ? 1 : 0
        isWholeDay = false
    }

    init(_ total: DayTotal, on date: Date, origin: Origin) {
        self.date = date
        words = total.words
        spokenWords = total.spokenWords
        arabicLetters = total.arabicLetters
        englishLetters = total.englishLetters
        appName = nil
        appBundleID = nil
        speakingTime = total.measured > 0 ? total.speaking : nil
        waitingTime = total.measured > 0 ? total.waiting : nil
        self.origin = origin
        dictations = total.dictations
        measuredDictations = total.measured
        isWholeDay = true
    }
}
