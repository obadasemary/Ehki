import SwiftUI

enum MarkForm {
    case large
    case middle
    case small

    var reach: Double { self == .small ? 46 : 48 }

    func draw(_ ink: MarkInk, in context: CGContext, bars: [MarkShape.Bar]? = nil, swell: Double = 1) {
        let voice = MarkInk.color(ink.voice)
        switch self {
        case .large:
            context.markLines(ink, width: 1.2, swell: swell)
            context.markBars(bars ?? MarkShape.fiveBars, width: 3.9, color: voice)
        case .middle:
            context.markLines(ink, count: 11, width: 2.4, alpha: 1, body: 0.25, swell: swell)
            context.markBars(bars ?? MarkShape.fiveBars.map { ($0.x, $0.half * 1.15) }, width: 3.9, color: voice)
        case .small:
            context.markSolid(ink.sharp)
            context.markBars(bars ?? MarkShape.threeBars, width: 5.4, color: voice)
        }
    }
}

extension CGContext {
    func fitMark(in size: CGSize, reach: Double) {
        translateBy(x: size.width / 2, y: size.height / 2)
        let scale = min(size.width, size.height) / (2 * reach)
        scaleBy(x: scale, y: scale)
    }
}

extension ThemeColors {
    var mark: MarkInk { MarkInk(english: english, blend: blend, arabic: arabic, voice: voice) }
    var greyMark: MarkInk { MarkInk(english: dim, blend: dim, arabic: dim, voice: voice) }
}

struct MarkView: View {
    let form: MarkForm
    let size: Double
    var isBroken = false
    @Environment(\.themeColors) private var colors

    var body: some View {
        Canvas { context, space in
            context.withCGContext { context in
                context.fitMark(in: space, reach: form.reach)
                form.draw(isBroken ? colors.greyMark : colors.mark, in: context, bars: isBroken ? [] : nil)
                if isBroken { context.markBang(MarkInk.color(colors.warning), width: 5) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct AppIcon: View {
    let size: Double

    var body: some View {
        Image(nsImage: picture).accessibilityHidden(true)
    }

    private var picture: NSImage {
        let space = NSRect(x: 0, y: 0, width: size, height: size)
        guard let icon = NSApp.applicationIconImage else { return NSImage() }
        guard let sharp = icon.bestRepresentation(for: NSRect(x: 0, y: 0, width: 256, height: 256), context: nil, hints: nil) else { return icon }
        return NSImage(size: space.size, flipped: false) { place in
            NSGraphicsContext.current?.imageInterpolation = .high
            return sharp.draw(in: place)
        }
    }
}
