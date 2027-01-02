public enum Key: Hashable, Sendable {
    case letter(String)
    case shift
    case delete
    case page(KeyPage)
    case alphabet
    case globe
    case space
    case enter
}

public enum KeyPage: Hashable, Sendable {
    case letters
    case numbers
    case symbols
}

public enum Alphabet: String, Codable, Sendable {
    case arabic
    case english

    public var other: Alphabet { self == .arabic ? .english : .arabic }
}

public enum KeyRows {
    public static func rows(_ alphabet: Alphabet, _ page: KeyPage, showsGlobe: Bool) -> [[Key]] {
        let bottom: [Key] = [.page(page == .letters ? .numbers : .letters)] + (showsGlobe ? [.globe] : []) + [.alphabet, .space, .enter]
        return upper(alphabet, page) + [bottom]
    }

    private static func upper(_ alphabet: Alphabet, _ page: KeyPage) -> [[Key]] {
        switch (alphabet, page) {
        case (.arabic, .letters): [letters("ضصثقفغعهخحج"), letters("شسيبلاتنمكط"), letters("ذءؤرىةوزظد") + [.delete]]
        case (.english, .letters): [letters("qwertyuiop"), letters("asdfghjkl"), [.shift] + letters("zxcvbnm") + [.delete]]
        case (_, .numbers): [letters("1234567890"), letters("-/:;()£&@\""), [.page(.symbols)] + letters(alphabet == .arabic ? ".،؟!'" : ".,?!'") + [.delete]]
        case (_, .symbols): [letters("[]{}#%^*+="), letters("_\\|~<>€$¥•"), [.page(.numbers)] + letters(alphabet == .arabic ? ".،؟!؛" : ".,?!'") + [.delete]]
        }
    }

    private static func letters(_ text: String) -> [Key] { text.map { .letter(String($0)) } }

    private static let others: [String: [String]] = [
        "ا": ["أ", "إ", "آ", "ٱ"], "ي": ["ئ", "ى"], "ى": ["ئ", "ي"], "و": ["ؤ"], "ه": ["ة"], "ة": ["ه"], "ل": ["لا", "لأ", "لإ", "لآ"],
        "ج": ["چ"], "ف": ["ڤ"], "ب": ["پ"], "ك": ["گ"], "ء": ["ّ", "َ", "ُ", "ِ", "ً", "ٌ", "ٍ", "ْ"],
        "a": ["à", "á", "â", "ä"], "c": ["ç"], "e": ["é", "è", "ê", "ë"], "i": ["í", "î", "ï"], "n": ["ñ"], "o": ["ó", "ô", "ö"],
        "s": ["ß", "ş"], "u": ["ú", "ù", "û", "ü"],
        "1": ["١"], "2": ["٢"], "3": ["٣"], "4": ["٤"], "5": ["٥"], "6": ["٦"], "7": ["٧"], "8": ["٨"], "9": ["٩"], "0": ["٠"],
        ".": ["…"], "-": ["–", "—", "ـ"], "\"": ["«", "»", "“", "”"], "'": ["’", "‘"], "£": ["€", "$"],
    ]

    public static func others(of letter: String) -> [String] { others[letter] ?? [] }
}

public struct Typing: Equatable, Sendable {
    public enum Shift: Equatable, Sendable { case off, once, locked }

    public enum Action: Equatable, Sendable {
        case insert(String)
        case delete
        case nextKeyboard
        case none
    }

    public private(set) var alphabet: Alphabet
    public private(set) var page = KeyPage.letters
    public private(set) var shift = Shift.off
    private var wasRaisedByHand = false
    private var lastShift: Double?
    private var lastSpace: Double?
    private static let doubleTap = 0.35

    public init(alphabet: Alphabet) { self.alphabet = alphabet }

    public func rows(showsGlobe: Bool) -> [[Key]] { KeyRows.rows(alphabet, page, showsGlobe: showsGlobe) }

    public func shown(_ letter: String) -> String { isRaised ? letter.uppercased() : letter }

    public var isRaised: Bool { alphabet == .english && page == .letters && shift != .off }

    public mutating func press(_ key: Key, before text: String?, at time: Double) -> [Action] {
        let space = lastSpace
        lastSpace = nil
        switch key {
        case let .letter(letter):
            let actions = [Action.insert(shown(letter))]
            if shift == .once { lower() }
            return actions
        case .space:
            lastSpace = time
            let wasOnNumbers = page != .letters
            page = .letters
            if let space, time - space < Self.doubleTap, !wasOnNumbers, let text, text.hasSuffix(" "), text.dropLast().last?.isLetter == true {
                lastSpace = nil
                return [.delete, .insert(". ")]
            }
            return [.insert(" ")]
        case .enter: return [.insert("\n")]
        case .delete: return [.delete]
        case .shift:
            if let lastShift, time - lastShift < Self.doubleTap {
                shift = .locked
                self.lastShift = nil
            } else {
                shift = shift == .off ? .once : .off
                lastShift = time
            }
            wasRaisedByHand = shift != .off
        case let .page(page): self.page = page
        case .alphabet:
            alphabet = alphabet.other
            page = .letters
            lower()
        case .globe: return [.nextKeyboard]
        }
        return [.none]
    }

    public mutating func look(at text: String?, capitalizes: Bool) {
        guard alphabet == .english, shift != .locked, !wasRaisedByHand else { return }
        shift = capitalizes && Self.startsSentence(after: text) ? .once : .off
    }

    private mutating func lower() {
        shift = .off
        wasRaisedByHand = false
    }

    static func startsSentence(after text: String?) -> Bool {
        guard let text, !text.isEmpty else { return true }
        if text.last == "\n" { return true }
        guard text.last?.isWhitespace == true else { return false }
        return text.last { !$0.isWhitespace }.map { ".!?؟".contains($0) } ?? true
    }
}

public enum Joining {
    public static func text(_ text: String, after before: String?) -> String {
        guard let last = before?.last, !last.isWhitespace, !"([{\"«“'".contains(last) else { return text + " " }
        return " " + text + " "
    }
}
