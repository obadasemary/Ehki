import AppKit

let folder = URL(filePath: CommandLine.arguments[1])
let size = CGSize(width: 600, height: 400)

func color(_ hex: Int, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
}

func write(_ text: String, size: Double, weight: NSFont.Weight, color: NSColor, y: Double) {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    (text as NSString).draw(in: CGRect(x: 0, y: y, width: 600, height: size * 1.6), withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style,
    ])
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!.retagging(with: .sRGB)!
    bitmap.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGradient(starting: color(0xF6F8FC), ending: color(0xE3E9FD))!.draw(in: CGRect(origin: .zero, size: size), angle: -90)
    write("اسحب احكي على Applications", size: 22, weight: .bold, color: color(0x171B2E), y: 332)
    write("Drag Ehki to Applications", size: 15, weight: .medium, color: color(0x566079), y: 306)
    let arrow = NSBezierPath()
    arrow.move(to: CGPoint(x: 258, y: 205))
    arrow.line(to: CGPoint(x: 340, y: 205))
    arrow.move(to: CGPoint(x: 322, y: 223))
    arrow.line(to: CGPoint(x: 340, y: 205))
    arrow.line(to: CGPoint(x: 322, y: 187))
    arrow.lineWidth = 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    color(0x4B6BE8).setStroke()
    arrow.stroke()
    NSGraphicsContext.current?.flushGraphics()
    try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: scale == 1 ? "background.png" : "background@2x.png"))
}
