import AppKit

@main
struct Icon {
    private static let pictures: [(size: Int, scale: Int, drawing: Int)] = [
        (16, 1, 16), (16, 2, 32), (32, 1, 32), (32, 2, 64), (128, 1, 1024), (128, 2, 1024), (256, 1, 1024), (256, 2, 1024), (512, 1, 1024),
        (512, 2, 1024),
    ]

    static func main() throws {
        let folder = URL(filePath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for picture in pictures {
            let side = picture.size * picture.scale
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            )!.retagging(with: .sRGB)!
            let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
            context.translateBy(x: 0, y: CGFloat(side))
            context.scaleBy(x: CGFloat(side) / CGFloat(picture.drawing), y: -CGFloat(side) / CGFloat(picture.drawing))
            draw(picture.drawing, in: context)
            context.flush()
            let name = "icon_\(picture.size)x\(picture.size)\(picture.scale == 2 ? "@2x" : "").png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
        }
    }

    private static func draw(_ size: Int, in context: CGContext) {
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
        let night = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [MarkInk.color(0x244282), MarkInk.color(0x0A1226)] as CFArray, locations: [0, 1]
        )!
        let light = CGPoint(x: square.minX + tile * 0.4, y: square.minY + tile * 0.28)
        context.drawRadialGradient(night, startCenter: light, startRadius: 0, endCenter: light, endRadius: tile * 0.85, options: .drawsAfterEndLocation)
        context.restoreGState()
        let border = square.insetBy(dx: tile * 0.002, dy: tile * 0.002)
        context.addPath(CGPath(roundedRect: border, cornerWidth: tile * 0.223, cornerHeight: tile * 0.223, transform: nil))
        context.setStrokeColor(MarkInk.color(0xFFFFFF, alpha: 0.2))
        context.setLineWidth(tile * 0.004)
        context.strokePath()
        context.translateBy(x: middle, y: middle)
        context.scaleBy(x: tile * share / 2 / 45.6, y: tile * share / 2 / 45.6)
        let voice = MarkInk.color(MarkInk.night.voice)
        switch size {
        case 16:
            context.markSolid(MarkInk.night.sharp, hole: (32, 21, 21))
            context.markBars([(-11.5, 4), (0, 11), (11.5, 4)], width: 7, color: voice)
        case 32:
            context.markSolid(MarkInk.night.sharp, hole: (31, 18.5, 21))
            context.markBars(MarkShape.threeBars, width: 5.4, color: voice)
        case 64:
            context.markLines(.night, count: 11, width: 2.4, alpha: 1, body: 0.42)
            context.markBars(MarkShape.threeBars, width: 5.6, color: voice)
        default:
            context.markLines(.night)
            context.markBars(MarkShape.fiveBars, width: 3.9, color: voice)
        }
    }
}
