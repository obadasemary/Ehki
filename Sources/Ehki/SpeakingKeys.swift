import Carbon.HIToolbox
import CoreGraphics
import EhkiCore
import Foundation

enum ModifierKey: String, CaseIterable, Codable {
    case function
    case leftControl
    case rightControl
    case leftOption
    case rightOption
    case leftShift
    case rightShift
    case leftCommand
    case rightCommand

    enum Family: Int, CaseIterable {
        case function
        case control
        case option
        case shift
        case command

        var flag: CGEventFlags {
            switch self {
            case .function: .maskSecondaryFn
            case .control: .maskControl
            case .option: .maskAlternate
            case .shift: .maskShift
            case .command: .maskCommand
            }
        }

        var name: String {
            switch self {
            case .function: "Fn 🌐"
            case .control: "Control ⌃"
            case .option: "Option ⌥"
            case .shift: "Shift ⇧"
            case .command: "Command ⌘"
            }
        }
    }

    var family: Family {
        switch self {
        case .function: .function
        case .leftControl, .rightControl: .control
        case .leftOption, .rightOption: .option
        case .leftShift, .rightShift: .shift
        case .leftCommand, .rightCommand: .command
        }
    }

    var keyCode: Int64 {
        switch self {
        case .function: 63
        case .leftControl: 59
        case .rightControl: 62
        case .leftOption: 58
        case .rightOption: 61
        case .leftShift: 56
        case .rightShift: 60
        case .leftCommand: 55
        case .rightCommand: 54
        }
    }

    var flag: UInt64 {
        switch self {
        case .function: CGEventFlags.maskSecondaryFn.rawValue
        case .leftControl: 0x1
        case .leftShift: 0x2
        case .rightShift: 0x4
        case .leftCommand: 0x8
        case .rightCommand: 0x10
        case .leftOption: 0x20
        case .rightOption: 0x40
        case .rightControl: 0x2000
        }
    }

    var name: String {
        switch self {
        case .function: String(localized: "Fn 🌐")
        case .leftControl: String(localized: "Left Control ⌃")
        case .rightControl: String(localized: "Right Control ⌃")
        case .leftOption: String(localized: "Left Option ⌥")
        case .rightOption: String(localized: "Right Option ⌥")
        case .leftShift: String(localized: "Left Shift ⇧")
        case .rightShift: String(localized: "Right Shift ⇧")
        case .leftCommand: String(localized: "Left Command ⌘")
        case .rightCommand: String(localized: "Right Command ⌘")
        }
    }

    static func pressed(in flags: UInt64) -> Set<ModifierKey> {
        Set(allCases.filter { flags & $0.flag != 0 })
    }
}

struct SpeakingKeys: Codable, Hashable, Identifiable {
    let modifiers: Set<ModifierKey>
    let key: Int64?
    var style: HoldKey.Style

    init(_ modifiers: Set<ModifierKey>, key: Int64? = nil, style: HoldKey.Style = .hold) {
        self.modifiers = modifiers
        self.key = key
        self.style = style
    }

    static let standard = [SpeakingKeys([.rightOption]), SpeakingKeys([.leftOption])]

    private var single: ModifierKey? { key == nil && modifiers.count == 1 ? modifiers.first : nil }

    var id: String {
        if let single { return single.rawValue }
        return Self.families(modifiers).map { "\($0)" }.joined(separator: "+") + (key.map { "+\($0)" } ?? "")
    }

    private static func families(_ keys: Set<ModifierKey>) -> [Int] {
        keys.map(\.family.rawValue).sorted()
    }

    func matches(_ pressed: Set<ModifierKey>, key: Int64? = nil) -> Bool {
        guard key == self.key else { return false }
        if let single { return pressed == [single] }
        return Self.families(pressed) == Self.families(modifiers)
    }

    func isCovered(by pressed: Set<ModifierKey>) -> Bool {
        if let single { return pressed.contains(single) }
        return ModifierKey.Family.allCases.allSatisfy { family in
            pressed.count { $0.family == family } >= modifiers.count { $0.family == family }
        }
    }

    func waitsForMore(among all: [SpeakingKeys]) -> Bool {
        guard key == nil else { return false }
        guard let single, [.rightOption, .rightCommand, .rightControl, .function].contains(single) else { return true }
        return all.contains { $0.id != id && $0.modifiers.contains { $0.family == single.family } && $0.single == nil }
    }

    enum Problem: Equatable {
        case needsModifier
        case alreadyUsed
    }

    func problem(among all: [SpeakingKeys]) -> Problem? {
        if all.contains(where: { $0.id == id }) { return .alreadyUsed }
        guard let key, !KeyNames.isFunctionKey(key) else { return nil }
        let families = Set(modifiers.map(\.family))
        return families.isDisjoint(with: [.control, .option, .function]) ? .needsModifier : nil
    }

    var title: String {
        if let single { return TextDirection.isolated(single.name) }
        let names = modifiers.map(\.family).sorted { $0.rawValue < $1.rawValue }.map(\.name) + (key.map { [KeyNames.name(of: $0)] } ?? [])
        return TextDirection.isolated(names.joined(separator: " + "))
    }

    static func title(of keys: [SpeakingKeys]) -> String {
        var keys = keys
        var titles: [String] = []
        let options = keys.filter { $0.single == .leftOption || $0.single == .rightOption }
        if options.count == 2 {
            keys.removeAll(where: options.contains)
            titles.append(TextDirection.isolated(ModifierKey.Family.option.name))
        }
        titles += keys.map(\.title)
        return titles.formatted(.list(type: .or).locale(Locale(identifier: AppLanguage.isArabic ? "ar" : "en")))
    }
}

struct KeyRecording: Equatable {
    private(set) var modifiers: Set<ModifierKey> = []
    private(set) var key: Int64?
    private var pressed: Set<ModifierKey> = []
    private var isKeyDown = false

    var isEmpty: Bool { modifiers.isEmpty && key == nil }

    var title: String { SpeakingKeys(modifiers, key: key).title }

    mutating func change(_ pressed: Set<ModifierKey>) -> SpeakingKeys? {
        self.pressed = pressed
        if key == nil { modifiers.formUnion(pressed) }
        return finished
    }

    mutating func press(_ code: Int64) {
        isKeyDown = true
        guard key == nil else { return }
        key = code
        modifiers = pressed
    }

    mutating func release(_ code: Int64) -> SpeakingKeys? {
        if code == key { isKeyDown = false }
        return finished
    }

    private var finished: SpeakingKeys? {
        guard pressed.isEmpty, !isKeyDown, !isEmpty else { return nil }
        let isPlain = key == nil && modifiers.count == 1
        return SpeakingKeys(modifiers, key: key, style: isPlain ? .hold : .press)
    }
}

enum KeyNames {
    private static let functionKeys: [Int64: String] = [
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    private static let others: [Int64: String] = [
        49: "Space", 36: "Return ↩", 76: "Enter ⌅", 48: "Tab ⇥", 51: "Delete ⌫", 117: "Delete ⌦", 123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "Home", 119: "End", 116: "Page Up", 121: "Page Down",
    ]

    static func isFunctionKey(_ code: Int64) -> Bool { functionKeys[code] != nil }

    static func name(of code: Int64) -> String {
        functionKeys[code] ?? others[code] ?? letter(code) ?? "\(code)"
    }

    private static func letter(_ code: Int64) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, characters.count, &length, &characters
            )
        }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return status == noErr && !text.isEmpty ? text.uppercased() : nil
    }
}
