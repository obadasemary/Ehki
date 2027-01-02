import AppKit
import EhkiCore
import SwiftUI

@MainActor
final class AccessibilityPanel: NSObject, NSWindowDelegate {
    static let tickTime = Duration.milliseconds(900)

    private unowned let model: AppModel
    private(set) var panel: NSPanel?

    init(model: AppModel) {
        self.model = model
    }

    func show(on screen: NSScreen?) {
        let panel = panel ?? makePanel()
        self.panel = panel
        if let area = (screen ?? NSScreen.main)?.visibleFrame {
            panel.setFrame(Self.frame(of: panel.frame.size, in: area), display: true)
        }
        model.place.float(panel)
    }

    static func frame(of size: CGSize, in area: CGRect) -> CGRect {
        CGRect(x: area.maxX - size.width - 24, y: max(area.minY, area.maxY - 96 - size.height), width: size.width, height: size.height)
    }

    private func fit(_ content: CGSize) {
        guard let panel else { return }
        let height = content.height + panel.frame.height - panel.contentLayoutRect.height
        guard abs(height - panel.frame.height) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y = frame.maxY - height
        if let area = panel.screen?.visibleFrame, frame.minY < area.minY { frame.origin.y = area.minY }
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    func hide() {
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }

    func windowShouldClose(_: NSWindow) -> Bool {
        model.firstRun.comeBack()
        return false
    }

    private func makePanel() -> NSPanel {
        let panel = QuietPanel(
            contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: true
        )
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.title = String(localized: "Accessibility")
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        let content = FirstClickView(
            rootView: AccessibilityPanelView(firstRun: model.firstRun) { [weak self] in self?.fit($0) }.followsAppLanguage().themed(model.settings)
        )
        content.sizingOptions = [.intrinsicContentSize]
        let size = CGSize(width: AccessibilityPanelView.width, height: content.fittingSize.height)
        content.sizingOptions = []
        panel.contentView = content
        panel.setContentSize(size)
        for button in [NSWindow.ButtonType.miniaturizeButton, .zoomButton] { panel.standardWindowButton(button)?.isHidden = true }
        panel.delegate = self
        return panel
    }
}

private final class QuietPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection { NSApplication.shared.userInterfaceLayoutDirection }
}
