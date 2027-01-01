import Foundation

public struct InsertionProcess: Equatable, Sendable {
    public let pid: Int32
    public let path: String?

    public init(pid: Int32, path: String?) {
        self.pid = pid
        self.path = path
    }

    var outermostApp: String? {
        guard let path, let end = path.range(of: ".app/") else { return nil }
        return String(path[..<end.lowerBound])
    }

    var isStandaloneApp: Bool {
        guard let path else { return false }
        return path.components(separatedBy: ".app/").count == 2 && !path.contains(".xpc/")
    }
}

public enum InsertionFocus {
    public static func app(focused: Int32?, elementOwner: InsertionProcess?, frontmost: Int32?) -> Int32? {
        if let focused, focused != frontmost { return focused }
        if let elementOwner, elementOwner.isStandaloneApp { return elementOwner.pid }
        return focused ?? frontmost
    }

    public static func isKnown(focused: Int32?, elementOwner: InsertionProcess?) -> Bool {
        focused != nil || elementOwner?.isStandaloneApp == true
    }
}
