import AppKit
@testable import Ehki
import EhkiCore
import Foundation
import Testing

private actor Microphone: Recording {
    func start() {}
    func stop() -> [Float] { [0.1] }
}

private actor Hello: SpeechEngine {
    func prepare() {}
    func transcribe(_: [Float], language _: SpokenLanguage) -> String { "hello" }
}

@MainActor
final class EdgeMarkTests {
    private let suite = "ehki.tests.\(UUID().uuidString)"
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: .titled, backing: .buffered, defer: true)
    private let box = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 100))
    private let far = CGRect(x: -20000, y: -20000, width: 1000, height: 800)
    private var pointer = CGPoint.zero
    private var model: AppModel!
    private var mark: EdgeMarkController!

    init() {
        window.isReleasedWhenClosed = false
        window.contentView!.addSubview(box)
        window.makeFirstResponder(box)
        let place = Place(
            folder: URL.temporaryDirectory.appending(path: suite), defaults: UserDefaults(suiteName: suite)!, listensToKeys: false,
            openLibrary: { MemoryLibrary() }, setLibraryAside: {}, canListen: { true }, canType: { true }, microphones: { [] },
            defaultMicrophone: { nil }, makeRecorder: { _, _ in Microphone() }, makeMeter: { _, _ in Microphone() }
        )
        model = AppModel(
            place: place, inserter: TextInserter { [window] in NSApp?.keyWindow ?? window }, tinyASR: Hello(), keyboardIsLocked: { false }
        )
        model.checkPermissions()
        let screens = [
            EdgeScreen(id: "a", frame: far, visible: far), EdgeScreen(id: "b", frame: far.offsetBy(dx: 1000, dy: 0), visible: far.offsetBy(dx: 1000, dy: 0)),
        ]
        mark = EdgeMarkController(model: model, pointer: { [unowned self] in pointer }, screens: { screens })
        mark.start()
    }

    isolated deinit {
        mark.panel.orderOut(nil)
        mark.label.orderOut(nil)
        UserDefaults.standard.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: .libraryDirectory.appending(path: "Preferences/\(suite).plist"))
    }

    private func send(_ kind: NSEvent.EventType, clicks: Int = 1) {
        mark.panel.sendEvent(NSEvent.mouseEvent(
            with: kind, location: NSPoint(x: 2, y: 20), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: mark.panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        )!)
    }

    private func click(clicks: Int = 1) {
        pointer = CGPoint(x: far.minX + 2, y: far.midY)
        send(.leftMouseDown, clicks: clicks)
        send(.leftMouseUp, clicks: clicks)
    }

    private func until(_ isTrue: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(20)
        while !isTrue() {
            guard ContinuousClock.now < deadline else {
                Issue.record("took too long")
                return
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func clickingItWritesInTheFieldThatHadTheFocus() async {
        let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
        click()
        #expect(model.session.isListening && model.session.isHandsFree)
        await until { model.session.phase == .listening }
        await until { mark.look.state == .listening }
        #expect(window.firstResponder === box)
        click()
        await until { !model.session.isBusy }
        #expect(model.session.phase == .finished(.written(.inserted, usedBackup: false)))
        #expect(box.string == "hello")
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == active)
    }

    @Test func itCanNeverTakeTheKeyboard() {
        for panel in [mark.panel, mark.label] {
            panel.makeKeyAndOrderFront(nil)
            #expect(!panel.canBecomeKey && !panel.canBecomeMain && !panel.isKeyWindow && !panel.isMainWindow)
            #expect(panel.styleMask.contains(.nonactivatingPanel))
        }
        #expect(mark.label.ignoresMouseEvents)
        #expect(mark.panel.contentView?.acceptsFirstMouse(for: nil) == true)
    }

    @Test func aDoubleClickStartsOnce() {
        click()
        click(clicks: 2)
        #expect(model.session.isListening)
        model.cancel()
    }

    @Test func draggingMovesItAndNeverStartsListening() {
        pointer = CGPoint(x: far.minX + 2, y: far.midY)
        send(.leftMouseDown)
        pointer.x += 3
        send(.leftMouseDragged)
        #expect(mark.look.edge == .left)
        pointer = CGPoint(x: far.maxX + 980, y: far.midY)
        send(.leftMouseDragged)
        #expect(mark.look.edge == .right)
        #expect(model.settings.edgeMark.spot == EdgeSpot())
        send(.leftMouseUp)
        #expect(!model.session.isBusy)
        #expect(model.settings.edgeMark.spot == EdgeSpot(edge: .right, share: 0.5, screen: "b"))
        #expect(EdgeMarkChoice(defaults: UserDefaults(suiteName: suite)!).spot == model.settings.edgeMark.spot)
    }

    @Test func itStaysOpenUnderAStillPointerAndClosesWhenItLeaves() async throws {
        for edge in ScreenEdge.allCases {
            model.settings.edgeMark.spot = EdgeSpot(edge: edge, screen: "a")
            await until { mark.look.edge == edge }
            pointer = switch edge {
            case .left: CGPoint(x: far.minX, y: far.midY)
            case .right: CGPoint(x: far.maxX, y: far.midY)
            case .bottom: CGPoint(x: far.midX, y: far.minY)
            }
            let surface = try #require(mark.panel.contentView as? EdgeMarkSurface)
            surface.onPointing?(true)
            surface.onPointing?(false)
            try await Task.sleep(for: .milliseconds(400))
            #expect(mark.look.isPointedAt && mark.label.isVisible)
            pointer = CGPoint(x: far.midX, y: far.midY)
            await until { !mark.look.isPointedAt }
            #expect(!mark.label.isVisible)
        }
    }

    @Test func pointingShowsTheKeysUntilItListens() async {
        pointer = CGPoint(x: far.minX + 2, y: far.midY)
        mark.point(true)
        #expect(mark.look.isPointedAt && mark.label.isVisible)
        model.toggleFromMenu()
        await until { !mark.label.isVisible }
        model.cancel()
        model.session.dismiss()
        await until { mark.label.isVisible }
        mark.point(false)
        #expect(!mark.label.isVisible)
    }

    @Test func itIsOnUntilTurnedOffAndRemembersIt() async {
        #expect(mark.panel.isVisible)
        model.settings.edgeMark.isShown = false
        await until { !mark.panel.isVisible }
        #expect(!EdgeMarkChoice(defaults: UserDefaults(suiteName: suite)!).isShown)
        model.settings.edgeMark.isShown = true
        await until { mark.panel.isVisible }
    }

    @Test func theMarkIsNoLargerThanItsShape() {
        #expect(mark.panel.frame == CGRect(x: far.minX, y: far.midY - 23, width: 6, height: 46))
        #expect(!mark.panel.isOpaque && mark.panel.backgroundColor == .clear)
    }
}
