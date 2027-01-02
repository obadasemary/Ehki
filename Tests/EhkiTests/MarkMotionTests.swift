@testable import Ehki
import AppKit
import Foundation
import Testing

@MainActor
struct MarkMotionTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func theBarsRiseQuicklyAndFallSlowly() {
        let follower = LevelFollower()
        #expect(follower.follow(0, at: start) == 0)
        #expect(abs(follower.follow(1, at: start + 0.06) - (1 - exp(-1))) < 0.001)
        for step in 1...60 { _ = follower.follow(1, at: start + 0.06 + Double(step) / 30) }
        let top = follower.level
        #expect(top > 0.99)
        #expect(abs(follower.follow(0, at: start + 2.06 + 0.18) - top * exp(-1)) < 0.001)
    }

    @Test func aRepeatedFrameChangesNothing() {
        let follower = LevelFollower()
        _ = follower.follow(0, at: start)
        let level = follower.follow(0.8, at: start + 0.03)
        #expect(follower.follow(0.8, at: start + 0.03) == level)
    }

    @Test func louderVoicesMakeTallerBarsInsideTheOpening() {
        for (quiet, loud) in zip(MarkShape.spoken(0), MarkShape.spoken(1)) {
            #expect(quiet.half < loud.half)
            #expect(quiet.half >= 1)
            #expect(loud.half + 2.5 < 21.5)
        }
    }

    @Test func nothingMovesUnlessItIsThinking() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 50, height: 50), styleMask: .titled, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = LayerPictureView(frame: NSRect(x: 0, y: 0, width: 36, height: 36))
        window.contentView?.addSubview(view)
        view.show(size: CGSize(width: 36, height: 36), key: 1) { $0.fill(CGRect(x: 0, y: 0, width: 36, height: 36)) }
        let picture = try #require(view.layer?.sublayers?.first)
        #expect(picture.contents != nil)
        #expect(picture.animationKeys() == nil)
        view.move(.turning)
        let turn = try #require(picture.animation(forKey: "motion") as? CABasicAnimation)
        #expect(turn.duration == 6 && turn.repeatCount == .infinity)
        view.move(.still)
        let back = try #require(picture.animation(forKey: "motion") as? CABasicAnimation)
        #expect(back.duration < 0.5 && back.repeatCount == 0)
        view.move(.fading)
        let fade = try #require(picture.animation(forKey: "motion") as? CABasicAnimation)
        #expect(fade.keyPath == "opacity" && fade.duration * 2 == 1.6)
        view.move(.still)
        #expect(picture.animationKeys() == nil)
    }
}
