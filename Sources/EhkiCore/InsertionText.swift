import Foundation

public enum InsertionText {
    public static func fitted(_ text: String, kind: InsertionAppKind, field: InsertionField?) -> String {
        guard field?.takesOneLine(in: kind) ?? (kind == .terminal) else { return text }
        return onOneLine(text)
    }

    public static func onOneLine(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    public static func clipboardWait(kind: InsertionAppKind, field: InsertionField?) -> Duration {
        field?.isNativeText(in: kind) == true ? .milliseconds(700) : .milliseconds(2500)
    }
}
