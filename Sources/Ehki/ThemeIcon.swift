import AppKit

enum ThemeName: String, CaseIterable {
    case sand
    case nabra
    case solarized
    case hibiscus
    case ink

    static let standard = sand
}

struct ThemeIcon: Equatable {
    let light, deep, border: Int
    let mark: MarkInk

    static func named(_ name: ThemeName) -> ThemeIcon {
        switch name {
        case .nabra: ThemeIcon(light: 0x244282, deep: 0x0A1226, border: 0xFFFFFF, mark: .night)
        case .sand: ThemeIcon(
            light: 0xFFE9C4, deep: 0xE9B878, border: 0xFFFFFF, mark: MarkInk(english: 0x2F7396, blend: 0x9A6A62, arabic: 0xC2542B, voice: 0x4A2C1C)
        )
        case .solarized: ThemeIcon(
            light: 0x08606A, deep: 0x002B36, border: 0xFFFFFF, mark: MarkInk(english: 0x268BD2, blend: 0x6C71C4, arabic: 0xD33682, voice: 0xFDF6E3)
        )
        case .hibiscus: ThemeIcon(
            light: 0xA32456, deep: 0x470F29, border: 0xFFFFFF, mark: MarkInk(english: 0xFFA85C, blend: 0xFF7F74, arabic: 0xFF5F97, voice: 0xFFF3EE)
        )
        case .ink: ThemeIcon(
            light: 0xFFFFFF, deep: 0xDCDCDE, border: 0x141415, mark: MarkInk(english: 0x1F5FD6, blend: 0x85528C, arabic: 0xE03A24, voice: 0x141415)
        )
        }
    }

    @MainActor private static var pictures: [ThemeName: NSImage] = [:]

    @MainActor
    static func show(_ name: ThemeName) {
        if name != .standard || !pictures.isEmpty {
            let picture = pictures[name] ?? named(name).picture()
            pictures[name] = picture
            NSApplication.shared.applicationIconImage = name == .standard ? nil : picture
            NSImage(named: NSImage.applicationIconName)?.setName(nil)
            picture.setName(NSImage.applicationIconName)
        }
        guard let app = Bundle.main.bundleIdentifier else { return }
        DistributedNotificationCenter.default().postNotificationName(.init("\(app).theme"), object: nil, deliverImmediately: true)
    }

    func picture() -> NSImage {
        let image = NSImage(size: NSSize(width: 128, height: 128))
        for side in [16, 32, 64, 128, 256, 512] { image.addRepresentation(bitmap(side)) }
        return image
    }

    func picture(_ size: Double) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(bitmap(256))
        return image
    }

    func bitmap(_ side: Int) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!.retagging(with: .sRGB)!
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        let drawing = side < 128 ? side : 1024
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: CGFloat(side) / CGFloat(drawing), y: -CGFloat(side) / CGFloat(drawing))
        draw(drawing, in: context)
        context.flush()
        return bitmap
    }

    private func draw(_ size: Int, in context: CGContext) {
        let (tile, share): (Double, Double) = switch size {
        case 16: (15, 0.9)
        case 32: (28, 0.87)
        case 64: (54, 0.85)
        default: (824, 0.8)
        }
        let middle = Double(size) / 2
        let square = CGRect(x: middle - tile / 2, y: middle - tile / 2, width: tile, height: tile)
        context.saveGState()
        context.addPath(CGPath(roundedRect: square, cornerWidth: tile * 0.225, cornerHeight: tile * 0.225, transform: nil))
        context.clip()
        let surface = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [MarkInk.color(light), MarkInk.color(deep)] as CFArray, locations: [0, 1]
        )!
        let center = CGPoint(x: square.minX + tile * 0.4, y: square.minY + tile * 0.28)
        context.drawRadialGradient(surface, startCenter: center, startRadius: 0, endCenter: center, endRadius: tile * 0.85, options: .drawsAfterEndLocation)
        context.restoreGState()
        let edge = square.insetBy(dx: tile * 0.002, dy: tile * 0.002)
        context.addPath(CGPath(roundedRect: edge, cornerWidth: tile * 0.223, cornerHeight: tile * 0.223, transform: nil))
        context.setStrokeColor(MarkInk.color(border, alpha: 0.2))
        context.setLineWidth(tile * 0.004)
        context.strokePath()
        context.translateBy(x: middle, y: middle)
        context.scaleBy(x: tile * share / 2 / 45.6, y: tile * share / 2 / 45.6)
        let voice = MarkInk.color(mark.voice)
        switch size {
        case 16:
            context.markSolid(mark.sharp, hole: (32, 21, 21))
            context.markBars([(-11.5, 4), (0, 11), (11.5, 4)], width: 7, color: voice)
        case 32:
            context.markSolid(mark.sharp, hole: (31, 18.5, 21))
            context.markBars(MarkShape.threeBars, width: 5.4, color: voice)
        case 64:
            context.markLines(mark, count: 11, width: 2.4, alpha: 1, body: 0.42)
            context.markBars(MarkShape.threeBars, width: 5.6, color: voice)
        default:
            context.markLines(mark)
            context.markBars(MarkShape.fiveBars, width: 3.9, color: voice)
        }
    }
}
