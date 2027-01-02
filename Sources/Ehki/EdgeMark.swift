import AppKit
import EhkiCore
import SwiftUI

@MainActor
final class EdgeMarkController {
    let panel = EdgeMarkPanel()
    let label = EdgeMarkPanel()
    let look = EdgeMarkLook()
    private unowned let model: AppModel
    private let pointer: () -> CGPoint
    private let readScreens: @MainActor () -> [EdgeScreen]
    private var screens: [EdgeScreen] = []
    private var target = CGRect.zero
    private var pressed: CGPoint?
    private var dragged: EdgeSpot?
    private(set) var isPointedAt = false
    private var following: Task<Void, Never>?

    init(
        model: AppModel, pointer: @escaping () -> CGPoint = { NSEvent.mouseLocation },
        screens: @escaping @MainActor () -> [EdgeScreen] = EdgeScreen.connected
    ) {
        self.model = model
        self.pointer = pointer
        readScreens = screens
        label.ignoresMouseEvents = true
        let surface = EdgeMarkSurface(content: EdgeMarkView(look: look) { [unowned model] in model.level }.themed(model.settings, isAlwaysDark: true))
        surface.onPointing = { [weak self] in self?.pointerCrossed(isEntering: $0) }
        surface.onPress = { [weak self] in self?.press() }
        surface.onDrag = { [weak self] in self?.drag() }
        surface.onRelease = { [weak self] in self?.release() }
        surface.onAccessibilityPress = { [weak self] in self?.click() }
        panel.contentView = surface
        panel.title = String(localized: "Ehki")
    }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter
        for (center, name) in [
            (NotificationCenter.default, NSApplication.didChangeScreenParametersNotification), (workspace, NSWorkspace.activeSpaceDidChangeNotification),
        ] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.screensChanged() }
            }
        }
        screens = readScreens()
        watch()
    }

    private func watch() {
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    func screensChanged() {
        screens = readScreens()
        update()
        point(panel.isVisible && isUnderPointer)
    }

    var state: EdgeMarkState {
        EdgeMarkState(
            phase: model.session.phase, canListen: model.canListen, canType: model.canType, isKeyboardBlocked: model.isKeyboardBlocked
        )
    }

    func update() {
        let state = state
        let speaks = EdgeMarkState.speaks(phase: model.session.phase, isHinting: model.isHinting)
        let keys = SpeakingKeys.title(of: model.settings.speakingKeys)
        let choice = (isShown: model.settings.edgeMark.isShown, spot: model.settings.edgeMark.spot)
        let spot = dragged ?? choice.spot
        guard choice.isShown, let screen = EdgeScreen.holding(spot, among: screens) else {
            isPointedAt = false
            following?.cancel()
            panel.orderOut(nil)
            label.orderOut(nil)
            return
        }
        if look.state != state {
            look.state = state
            panel.contentView?.setAccessibilityLabel(state.spoken)
        }
        if look.edge != spot.edge { look.edge = spot.edge }
        if look.isPointedAt != isPointedAt { look.isPointedAt = isPointedAt }
        move(to: spot.frame(
            thickness: state.thickness(isPointedAt: isPointedAt), length: state.length(isPointedAt: isPointedAt), in: screen.area
        ))
        if isPointedAt, dragged == nil, speaks {
            let view = NSHostingView(rootView: EdgeMarkLabel(state: state, keys: keys).followsAppLanguage().themed(model.settings, isAlwaysDark: true))
            label.contentView = view
            label.setFrame(EdgeSpot.label(view.fittingSize, beside: target, edge: spot.edge, in: screen.area), display: true)
            label.orderFrontRegardless()
        } else if label.isVisible {
            label.orderOut(nil)
        }
    }

    private func move(to frame: CGRect) {
        let grows = dragged == nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if target != frame {
            target = frame
            if panel.isVisible {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = grows ? 0.14 : 0
                    panel.animator().setFrame(frame, display: true)
                }
            } else {
                panel.setFrame(frame, display: true)
            }
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private var isUnderPointer: Bool { target.insetBy(dx: -1, dy: -1).contains(pointer()) }

    private func pointerCrossed(isEntering: Bool) {
        point(isEntering || isUnderPointer)
    }

    func point(_ isPointedAt: Bool) {
        guard pressed == nil, self.isPointedAt != isPointedAt else { return }
        self.isPointedAt = isPointedAt
        if isPointedAt { screens = readScreens() }
        update()
        followPointer()
    }

    private func followPointer() {
        following?.cancel()
        following = nil
        guard isPointedAt else { return }
        following = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, let self else { return }
                if !isUnderPointer { point(false) }
            }
        }
    }

    private func press() {
        pressed = pointer()
        screens = readScreens()
    }

    private func drag() {
        guard let pressed else { return }
        let point = pointer()
        guard dragged != nil || hypot(point.x - pressed.x, point.y - pressed.y) > 4 else { return }
        guard let screen = EdgeScreen.under(point, among: screens) else { return }
        dragged = EdgeSpot.nearest(to: point, in: screen.area, screen: screen.id)
        update()
    }

    private func release() {
        guard pressed != nil else { return }
        pressed = nil
        if let dragged {
            self.dragged = nil
            model.settings.edgeMark.spot = dragged
        } else if isUnderPointer {
            click()
        }
        isPointedAt = isUnderPointer
        update()
        followPointer()
    }

    func click() {
        switch state.click {
        case .toggle: model.toggleFromMenu()
        case let .fix(block): model.fix(block)
        case nil: break
        }
    }
}

extension AppModel {
    func fix(_ block: EdgeMarkState.Block) {
        guard settings.finishedSetup else { return windows.show(self, .home) }
        switch block {
        case .microphone: askForMicrophone()
        case .accessibility: askForAccessibility()
        case .keyboard: windows.show(self, .home)
        }
    }
}

final class EdgeMarkPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frame: NSRect, to _: NSScreen?) -> NSRect { frame }
}

final class EdgeMarkSurface: NSView {
    var onPointing: ((Bool) -> Void)?
    var onPress: (() -> Void)?
    var onDrag: (() -> Void)?
    var onRelease: (() -> Void)?
    var onAccessibilityPress: (() -> Void)?

    init(content: some View) {
        super.init(frame: .zero)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        host.frame = bounds
        addSubview(host)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(EdgeMarkState.ready.spoken)
        setAccessibilityChildren([])
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
    override func mouseEntered(with _: NSEvent) { onPointing?(true) }
    override func mouseExited(with _: NSEvent) { onPointing?(false) }
    override func mouseDown(with event: NSEvent) { if event.clickCount < 2 { onPress?() } }
    override func mouseDragged(with _: NSEvent) { onDrag?() }
    override func mouseUp(with _: NSEvent) { onRelease?() }

    override func accessibilityPerformPress() -> Bool {
        onAccessibilityPress?()
        return true
    }
}

extension EdgeScreen {
    @MainActor
    static func connected() -> [EdgeScreen] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let height = NSScreen.screens.first?.frame.height ?? 0
        let windows = list.compactMap { window -> CGRect? in
            guard window[kCGWindowLayer] as? Int == 0, let bounds = window[kCGWindowBounds] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds).map { PillSpot.flipped($0, screenHeight: height) }
        }
        return NSScreen.screens.map { screen in
            EdgeScreen(id: screen.stableID, frame: screen.frame, visible: screen.visibleFrame, notch: screen.safeAreaInsets.top, windows: windows)
        }
    }
}

private extension NSScreen {
    var stableID: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let id = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, id) as String
    }
}
