import AppKit
import EhkiCore
import SwiftUI

enum MenuBarMark {
    enum State: Equatable {
        case waiting
        case recording
        case thinking

        init(_ phase: DictationSession.Phase) {
            self = switch phase {
            case .listening: .recording
            case .working: .thinking
            case .idle, .starting, .finished: .waiting
            }
        }
    }

    static let step = Duration.milliseconds(200)
    private static let waiting = image(.waiting)
    private static let recording = image(.recording)
    private static let fading = (0..<8).map { step in
        image(.waiting, strength: 0.8 + 0.2 * cos(Double(step) / 8 * 2 * .pi))
    }

    static func picture(_ state: State, step: Int = 0) -> NSImage {
        switch state {
        case .waiting: waiting
        case .recording: recording
        case .thinking: fading[step % fading.count]
        }
    }

    static func image(_ state: State, strength: Double = 1) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { space in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.fitMark(in: space.size, reach: 47)
            context.setAlpha(strength)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            draw(state, in: context)
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func draw(_ state: State, in context: CGContext) {
        let black = MarkInk.color(0)
        context.setFillColor(black)
        if state == .recording {
            context.addPath(MarkShape.silhouette(grow: 2))
            context.fillPath()
            context.setBlendMode(.clear)
            context.markBars([(-17, 7), (0, 18), (17, 7)], width: 9, color: black)
        } else {
            context.addPath(MarkShape.solid(hole: (32, 22, 21)))
            context.fillPath(using: .evenOdd)
            context.markBars([(-13, 0.1), (0, 0.1), (13, 0.1)], width: 10, color: black)
        }
    }
}

struct MenuBarLabel: View {
    let session: DictationSession
    var isMeeting = false
    @SwiftUI.State private var step = 0

    var body: some View {
        let state = MenuBarMark.State(session.phase)
        let picture = MenuBarMark.picture(state, step: step)
        Image(nsImage: isMeeting ? MeetingMark.added(to: picture) : picture)
            .accessibilityLabel(isMeeting ? "Ehki is recording a meeting" : "Ehki")
            .task(id: state) {
                step = 0
                guard state == .thinking else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: MenuBarMark.step)
                    step += 1
                }
            }
    }
}
