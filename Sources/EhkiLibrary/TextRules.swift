import Foundation

public enum TextRules {
    public static func folded(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.lowercased().precomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x20...0x7E:
                result.append(scalar)
            case 0x0622, 0x0623, 0x0625, 0x0671:
                result.append("\u{0627}")
            case 0x0629:
                result.append("\u{0647}")
            case 0x0649:
                result.append("\u{064A}")
            case 0x0640:
                continue
            case 0x0660...0x0669:
                result.append(Unicode.Scalar(UInt8(scalar.value - 0x0660 + 0x30)))
            case 0x06F0...0x06F9:
                result.append(Unicode.Scalar(UInt8(scalar.value - 0x06F0 + 0x30)))
            case 0x00C0...0x024F, 0x1E00...0x1EFF:
                result.append(String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars.first ?? scalar)
            default:
                switch scalar.properties.generalCategory {
                case .nonspacingMark, .format: continue
                default: result.append(scalar)
                }
            }
        }
        return String(result)
    }

    public static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || "،؛؟?!…—".contains($0) }.count { piece in
            piece != "و" && piece.last != "ـ" && piece.contains { $0.isLetter || $0.isNumber }
        }
    }
}
