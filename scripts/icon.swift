import AppKit

let folder = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let side = CGFloat(size * scale)
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let tile = NSRect(x: side * 0.1, y: side * 0.1, width: side * 0.8, height: side * 0.8)
        let shape = NSBezierPath(roundedRect: tile, xRadius: side * 0.18, yRadius: side * 0.18)
        NSGradient(
            starting: NSColor(red: 0.07, green: 0.45, blue: 0.42, alpha: 1), ending: NSColor(red: 0.03, green: 0.22, blue: 0.27, alpha: 1)
        )!.draw(in: shape, angle: -90)
        for (index, height) in [0.16, 0.30, 0.44, 0.26, 0.36, 0.14].enumerated() {
            let width = side * 0.055
            let x = side * 0.5 + (CGFloat(index) - 2.5) * side * 0.1 - width / 2
            NSColor(white: 1, alpha: index == 2 ? 1 : 0.9).setFill()
            NSBezierPath(
                roundedRect: NSRect(x: x, y: side * (0.5 - height / 2), width: width, height: side * height), xRadius: width / 2, yRadius: width / 2
            ).fill()
        }
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
    }
}
