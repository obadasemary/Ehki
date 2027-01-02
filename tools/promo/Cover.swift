import SwiftUI

extension Typing {
    func cover(in context: GraphicsContext) {
        let wide = layout.isWide
        let title = wide ? CGPoint(x: 706, y: 214) : CGPoint(x: 270, y: 236)
        let size = wide ? 78.0 : 82.0
        let body = kit.jelly(2.62, radius: wide ? 84 : 78, moves: [Move(movement: .happy, start: 0.5)]) { _ in
            wide ? CGPoint(x: 255, y: 204) : CGPoint(x: 270, y: 610)
        }
        kit.page(context, glow: CGPoint(x: body.bell.pose[.x], y: body.bell.pose[.y]), reach: 430)
        kit.headline("نسيت تغيّر", size: size, at: title, t: 9, in: context)
        kit.headline("اللغة تاني؟", size: size, at: title.moved(0, size * 1.18), t: 9, ink: \.arabic, in: context)
        let card = wide ? CGRect(x: 90, y: 372, width: 330, height: 92) : CGRect(x: 90, y: 404, width: 360, height: 98)
        kit.panel(card, in: context)
        let text = "hfujgd hg"
        let width = IntroWord.outline(text, font: Face.font(50), isRightToLeft: false).width
        let base = Double(card.midY) + 15
        kit.label(text, size: 50, at: CGPoint(x: card.midX - 5, y: base), ink: \.ink, weight: .bold, isRightToLeft: false, in: context)
        kit.caret(CGRect(x: Double(card.midX) + width / 2 + 2, y: base - 42, width: 3.6, height: 54), t: 0, ink: \.english, in: context)
        body.draw(in: context, colors: kit.colors, loudness: 0.5)
        let name = wide ? CGPoint(x: 706, y: 420) : CGPoint(x: 270, y: 796)
        kit.label("احكي", size: wide ? 46 : 44, at: name, ink: \.ink, weight: .bold, in: context)
    }
}

extension Kit {
    func panel(_ frame: CGRect, in context: GraphicsContext) {
        let shape = Path(roundedRect: frame, cornerRadius: 20)
        var shade = context
        shade.addFilter(.shadow(color: color(\.voice).opacity(0.16), radius: 16, y: 10))
        shade.fill(shape, with: .color(color(\.card)))
        context.stroke(shape, with: .color(color(\.line)), lineWidth: 1.2)
    }
}
