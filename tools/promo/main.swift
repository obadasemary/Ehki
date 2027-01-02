import AppKit
import SwiftUI
import UniformTypeIdentifiers

typealias Draw = @MainActor (Double, GraphicsContext) -> Void

@MainActor
func image(_ size: CGSize, _ time: Double, _ draw: @escaping Draw) -> CGImage {
    let renderer = ImageRenderer(content: Canvas { context, _ in draw(time, context) }.frame(width: size.width, height: size.height))
    renderer.scale = 2
    renderer.isOpaque = true
    return renderer.cgImage!
}

func save(_ image: CGImage, to path: String) {
    guard let file = CGImageDestinationCreateWithURL(URL(filePath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else { fatalError(path) }
    CGImageDestinationAddImage(file, image, nil)
    CGImageDestinationFinalize(file)
}

@MainActor
func film(_ name: String, _ layout: Layout) -> (length: Double, draw: Draw, sound: (String, String) -> Sound) {
    switch name {
    case "typing": let film = Typing(layout); return (Typing.length, { film.draw($0, in: $1) }, Typing.sound)
    default: fatalError(name)
    }
}

let words = CommandLine.arguments
Face.register(words[1])
let layout: Layout = words[3] == "wide" ? .wide : .tall
let (length, draw, sound) = film(words[2], layout)
switch words[4] {
case "still":
    for time in words.dropFirst(6) { save(image(layout.size, Double(time)!, draw), to: "\(words[5])/\(time).png") }
case "length": print(length)
case "cover": save(image(layout.size, 0) { _, context in Typing(layout).cover(in: context) }, to: words[5])
case "sound": sound(words[6], words[7]).write(to: words[5])
case "frames":
    let (rate, first, last) = (Double(words[5])!, Int(words[6])!, min(Int(words[7])!, Int(length * Double(words[5])!)))
    let (width, height) = (Int(layout.size.width * 2), Int(layout.size.height * 2))
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    )!
    for frame in first..<max(first, last) {
        autoreleasepool {
            context.draw(image(layout.size, Double(frame) / rate, draw), in: CGRect(x: 0, y: 0, width: width, height: height))
            FileHandle.standardOutput.write(Data(bytesNoCopy: context.data!, count: width * height * 4, deallocator: .none))
        }
    }
default: fatalError(words[4])
}
