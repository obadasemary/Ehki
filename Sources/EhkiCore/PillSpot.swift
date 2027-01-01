import CoreGraphics

public enum PillSpot {
    private static let gap = 8.0
    private static let tallField = 160.0
    private static let chatBox = 120.0

    public static func frame(size: CGSize, near spot: TypingSpot?, in area: CGRect) -> CGRect {
        var center = CGPoint(x: area.midX, y: area.minY + 36 + size.height / 2)
        if let caret = spot?.caret {
            center = CGPoint(x: caret.midX, y: caret.maxY + gap + size.height / 2)
            if center.y + size.height / 2 > area.maxY { center.y = caret.minY - gap - size.height / 2 }
        } else if let field = spot?.field {
            let isTall = field.height > tallField
            center = CGPoint(x: field.midX, y: isTall ? field.minY + gap + size.height / 2 : field.maxY + gap + size.height / 2)
            if center.y + size.height / 2 > area.maxY { center.y = field.minY - gap - size.height / 2 }
        } else if let window = spot?.window {
            center = CGPoint(x: window.midX, y: window.minY + chatBox + size.height / 2)
        }
        let x = min(max(center.x - size.width / 2, area.minX), max(area.minX, area.maxX - size.width))
        let y = min(max(center.y - size.height / 2, area.minY), max(area.minY, area.maxY - size.height))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    public static func flipped(_ rect: CGRect, screenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: screenHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}
