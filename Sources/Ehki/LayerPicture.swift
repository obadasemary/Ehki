import AppKit
import SwiftUI

struct LayerPicture<Key: Equatable>: NSViewRepresentable {
    let size: CGSize
    let key: Key
    var motion = LayerMotion.still
    let draw: (CGContext) -> Void

    func makeNSView(context _: Context) -> LayerPictureView { LayerPictureView() }

    func updateNSView(_ view: LayerPictureView, context _: Context) {
        view.show(size: size, key: key, draw: draw)
        view.move(motion)
    }

    func sizeThatFits(_: ProposedViewSize, nsView _: LayerPictureView, context _: Context) -> CGSize? { size }
}

enum LayerMotion: Equatable {
    case still
    case turning
    case fading
    case turned(Double)
}

final class LayerPictureView: NSView {
    static let turnTime = 6.0
    static let fadeTime = 1.6
    static let returnTime = 0.35
    private let picture = CALayer()
    private var motion = LayerMotion.still
    private var size = CGSize.zero
    private var key: Any?
    private var draw: ((CGContext) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(picture)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func hitTest(_: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func layout() {
        super.layout()
        quietly { picture.position = CGPoint(x: bounds.midX, y: bounds.midY) }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        render()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        render()
        start(motion)
    }

    func show<Key: Equatable>(size: CGSize, key: Key, draw: @escaping (CGContext) -> Void) {
        self.draw = draw
        guard self.size != size || self.key as? Key != key else { return }
        (self.size, self.key) = (size, key)
        render()
    }

    func move(_ new: LayerMotion) {
        guard new != motion else { return }
        let angle = picture.presentation()?.value(forKeyPath: "transform.rotation.z") as? Double ?? 0
        let wasTurning = motion == .turning
        motion = new
        start(new)
        guard wasTurning, new == .still else { return }
        let back = CABasicAnimation(keyPath: "transform.rotation.z")
        back.fromValue = angle
        back.toValue = 0
        back.duration = Self.returnTime
        back.timingFunction = CAMediaTimingFunction(name: .easeOut)
        picture.add(back, forKey: "motion")
    }

    private func start(_ motion: LayerMotion) {
        picture.removeAnimation(forKey: "motion")
        quietly {
            if case let .turned(degrees) = motion {
                picture.transform = CATransform3DMakeRotation(-degrees * .pi / 180, 0, 0, 1)
            } else {
                picture.transform = CATransform3DIdentity
            }
        }
        switch motion {
        case .still, .turned: break
        case .turning:
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = -2 * Double.pi
            turn.duration = Self.turnTime
            turn.repeatCount = .infinity
            turn.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 60, preferred: 30)
            picture.add(turn, forKey: "motion")
        case .fading:
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0.6
            fade.duration = Self.fadeTime / 2
            fade.autoreverses = true
            fade.repeatCount = .infinity
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            fade.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 15)
            picture.add(fade, forKey: "motion")
        }
    }

    private func render() {
        guard let draw, let window, size.width > 0 else { return }
        let scale = window.backingScaleFactor
        guard let context = CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        draw(context)
        quietly {
            picture.contentsScale = scale
            picture.contents = context.makeImage()
            picture.bounds = CGRect(origin: .zero, size: size)
        }
    }

    private func quietly(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
