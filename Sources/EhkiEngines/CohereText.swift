import EhkiCore
import Foundation

public enum CohereText {
    private static let longestPhrase = 8
    private static let mostRepeats = 8

    static func checked(_ heard: HeardSpeech) throws -> String {
        guard heard.isComplete, !isStuck(heard.text) else { throw EngineError.badAnswer }
        return heard.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func hasOtherAlphabets(_ text: String) -> Bool {
        withoutOtherAlphabets(text).count != text.split(whereSeparator: \.isWhitespace).joined(separator: " ").count
    }

    public static func isStuck(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        return (1...longestPhrase).contains { length in
            var same = 0
            for index in words.indices.dropFirst(length) {
                same = words[index] == words[index - length] ? same + 1 : 0
                if same >= length * (mostRepeats - 1) { return true }
            }
            return false
        }
    }

    static func withoutOtherAlphabets(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).filter { word in
            word.unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || isArabicOrLatin($0) }
        }
        .joined(separator: " ")
    }

    private static func isArabicOrLatin(_ letter: Unicode.Scalar) -> Bool {
        switch letter.value {
        case 0x41...0x24F, 0x300...0x36F, 0x600...0x6FF, 0x750...0x77F, 0x1E00...0x1EFF, 0xFB50...0xFDFF, 0xFE70...0xFEFF: true
        default: false
        }
    }
}
