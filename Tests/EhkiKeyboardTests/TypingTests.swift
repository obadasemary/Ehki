@testable import EhkiKeyboard
import Testing

struct TypingTests {
    private func write(_ keys: [Key], in alphabet: Alphabet, capitalizes: Bool = true, every step: Double = 1) -> (String, Typing) {
        var typing = Typing(alphabet: alphabet)
        var text = ""
        typing.look(at: text, capitalizes: capitalizes)
        for (index, key) in keys.enumerated() {
            for action in typing.press(key, before: text, at: Double(index) * step) {
                switch action {
                case let .insert(new): text += new
                case .delete: text = String(text.dropLast())
                case .nextKeyboard, .none: break
                }
            }
            typing.look(at: text, capitalizes: capitalizes)
        }
        return (text, typing)
    }

    @Test func everyArabicLetterIsThere() {
        let keys = Set(KeyRows.rows(.arabic, .letters, showsGlobe: true).joined())
        for letter in "ابتثجحخدذرزسشصضطظعغفقكلمنهويىةءؤ" { #expect(keys.contains(.letter(String(letter))), "\(letter)") }
        for letter in "أإآئ" { #expect(["ا", "ي"].contains { KeyRows.others(of: $0).contains(String(letter)) }, "\(letter)") }
        #expect(keys.isSuperset(of: [.delete, .globe, .space, .enter, .alphabet, .page(.numbers)]))
    }

    @Test func everyEnglishLetterIsThere() {
        let keys = Set(KeyRows.rows(.english, .letters, showsGlobe: false).joined())
        for letter in "abcdefghijklmnopqrstuvwxyz" { #expect(keys.contains(.letter(String(letter)))) }
        #expect(!keys.contains(.globe) && keys.contains(.shift))
    }

    @Test(arguments: [Alphabet.arabic, .english]) func numbersAreWesternAndEveryPageLeadsBack(alphabet: Alphabet) {
        let numbers = Set(KeyRows.rows(alphabet, .numbers, showsGlobe: true).joined())
        for digit in 0...9 { #expect(numbers.contains(.letter("\(digit)"))) }
        #expect(numbers.contains(.page(.letters)) && numbers.contains(.page(.symbols)))
        let symbols = Set(KeyRows.rows(alphabet, .symbols, showsGlobe: true).joined())
        #expect(symbols.contains(.page(.letters)) && symbols.contains(.page(.numbers)) && symbols.contains(.delete))
    }

    @Test func sentencesStartWithACapital() {
        let (text, _) = write([.letter("h"), .letter("i"), .letter("."), .space, .letter("o"), .letter("k")], in: .english)
        #expect(text == "Hi. Ok")
        #expect(write([.letter("h")], in: .english, capitalizes: false).0 == "h")
    }

    @Test func shiftWorksOnceOrStays() {
        #expect(write([.letter("a"), .shift, .letter("b"), .letter("c")], in: .english).0 == "ABc")
        var typing = Typing(alphabet: .english)
        _ = typing.press(.shift, before: nil, at: 0)
        _ = typing.press(.shift, before: nil, at: 0.2)
        #expect(typing.shift == .locked)
        typing.look(at: "abc", capitalizes: true)
        #expect(typing.press(.letter("a"), before: "abc", at: 1) == [.insert("A")] && typing.shift == .locked)
        _ = typing.press(.shift, before: nil, at: 2)
        #expect(typing.shift == .off)
    }

    @Test func aShiftPressedByHandIsNotUndone() {
        var typing = Typing(alphabet: .english)
        _ = typing.press(.shift, before: "abc", at: 0)
        typing.look(at: "abc", capitalizes: true)
        #expect(typing.isRaised)
    }

    @Test func twoQuickSpacesMakeAFullStop() {
        #expect(write([.letter("a"), .space, .space], in: .english, every: 0.1).0 == "A. ")
        #expect(write([.letter("ا"), .space, .space], in: .arabic, every: 0.1).0 == "ا. ")
        #expect(write([.letter("a"), .space, .space], in: .english).0 == "A  ")
        #expect(write([.letter("a"), .space, .space, .space], in: .english, every: 0.1).0 == "A.  ")
    }

    @Test func aSpaceLeavesTheNumbers() {
        let (text, typing) = write([.page(.numbers), .letter("5"), .space], in: .arabic)
        #expect(text == "5 " && typing.page == .letters)
    }

    @Test func theLanguageKeyChangesTheLetters() {
        let (_, typing) = write([.page(.numbers), .alphabet], in: .arabic)
        #expect(typing.alphabet == .english && typing.page == .letters)
    }

    @Test func spokenTextKeepsOneSpaceAround() {
        #expect(Joining.text("merge", after: nil) == "merge ")
        #expect(Joining.text("merge", after: "اعمل") == " merge ")
        #expect(Joining.text("merge", after: "اعمل ") == "merge ")
        #expect(Joining.text("merge", after: "(") == "merge ")
    }
}
