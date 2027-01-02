import AppKit

@main
struct PhoneIcon {
    static func main() throws {
        let side = 1_024
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        let icon = ThemeIcon.named(.standard)
        let surface = CGGradient(colorsSpace: space, colors: [MarkInk.color(icon.light), MarkInk.color(icon.deep)] as CFArray, locations: [0, 1])!
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: 1, y: -1)
        let center = CGPoint(x: Double(side) * 0.4, y: Double(side) * 0.28)
        context.drawRadialGradient(
            surface, startCenter: center, startRadius: 0, endCenter: center, endRadius: Double(side) * 0.85, options: .drawsAfterEndLocation
        )
        context.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        let scale = Double(side) * 0.78 / 2 / 45.6
        context.scaleBy(x: scale, y: scale)
        context.markLines(icon.mark)
        context.markBars(MarkShape.fiveBars, width: 3.9, color: MarkInk.color(icon.mark.voice))
        let picture = NSBitmapImageRep(cgImage: context.makeImage()!)
        try picture.representation(using: .png, properties: [:])!.write(to: URL(filePath: CommandLine.arguments[1]))
    }
}
