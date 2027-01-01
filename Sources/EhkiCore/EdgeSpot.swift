import CoreGraphics

public enum ScreenEdge: String, CaseIterable, Codable, Sendable {
    case left
    case right
    case bottom

    public var isSide: Bool { self != .bottom }
}

public struct EdgeSpot: Codable, Equatable, Sendable {
    public static let longest = 56.0
    private static let margin = 8.0
    private static let gap = 8.0

    public var edge: ScreenEdge
    public var share: Double
    public var screen: String?

    public init(edge: ScreenEdge = .left, share: Double = 0.5, screen: String? = nil) {
        self.edge = edge
        self.share = share
        self.screen = screen
    }

    public func frame(thickness: CGFloat, length: CGFloat, in area: CGRect) -> CGRect {
        let share = share.isFinite ? min(max(share, 0), 1) : 0.5
        let (first, last) = Self.ends(edge, in: area)
        let middle = first + (last - first) * share
        return switch edge {
        case .left: CGRect(x: area.minX, y: middle - length / 2, width: thickness, height: length)
        case .right: CGRect(x: area.maxX - thickness, y: middle - length / 2, width: thickness, height: length)
        case .bottom: CGRect(x: middle - length / 2, y: area.minY, width: length, height: thickness)
        }
    }

    public static func nearest(to point: CGPoint, in area: CGRect, screen: String?) -> EdgeSpot {
        let distances: [(ScreenEdge, CGFloat)] = [(.left, point.x - area.minX), (.right, area.maxX - point.x), (.bottom, point.y - area.minY)]
        let edge = distances.min { $0.1 < $1.1 }?.0 ?? .left
        let (first, last) = ends(edge, in: area)
        let share = first == last ? 0.5 : ((edge.isSide ? point.y : point.x) - first) / (last - first)
        return EdgeSpot(edge: edge, share: min(max(share, 0), 1), screen: screen)
    }

    public static func label(_ size: CGSize, beside mark: CGRect, edge: ScreenEdge, in area: CGRect) -> CGRect {
        let corner = switch edge {
        case .left: CGPoint(x: mark.maxX + gap, y: mark.midY - size.height / 2)
        case .right: CGPoint(x: mark.minX - gap - size.width, y: mark.midY - size.height / 2)
        case .bottom: CGPoint(x: mark.midX - size.width / 2, y: mark.maxY + gap)
        }
        return CGRect(
            x: min(max(corner.x, area.minX), max(area.minX, area.maxX - size.width)),
            y: min(max(corner.y, area.minY), max(area.minY, area.maxY - size.height)), width: size.width, height: size.height
        )
    }

    private static func ends(_ edge: ScreenEdge, in area: CGRect) -> (CGFloat, CGFloat) {
        let inset = margin + longest / 2
        return edge.isSide ? (area.maxY - inset, area.minY + inset) : (area.minX + inset, area.maxX - inset)
    }
}

public struct EdgeScreen: Equatable, Sendable {
    public let id: String?
    public let frame: CGRect
    public let area: CGRect

    public init(id: String?, frame: CGRect, visible: CGRect, notch: CGFloat = 0, windows: [CGRect] = []) {
        self.id = id
        self.frame = frame
        let tall = windows.filter { window in
            abs(window.minY - frame.minY) <= 1 && window.height >= frame.height - notch - 1 && window.minX >= frame.minX - 1
                && window.maxX <= frame.maxX + 1
        }
        let left = tall.contains { $0.minX <= frame.minX + 1 } ? frame.minX : visible.minX
        let right = tall.contains { $0.maxX >= frame.maxX - 1 } ? frame.maxX : visible.maxX
        let bottom = tall.isEmpty ? visible.minY : frame.minY
        area = CGRect(x: left, y: bottom, width: right - left, height: visible.maxY - bottom)
    }

    public static func holding(_ spot: EdgeSpot, among screens: [EdgeScreen]) -> EdgeScreen? {
        screens.first { $0.id == spot.screen && $0.id != nil } ?? screens.first
    }

    public static func under(_ point: CGPoint, among screens: [EdgeScreen]) -> EdgeScreen? {
        screens.min { $0.distance(to: point) < $1.distance(to: point) }
    }

    private func distance(to point: CGPoint) -> CGFloat {
        hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY))
    }
}
