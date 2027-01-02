import AppKit
import EhkiMeetings
import SwiftUI

enum MeetingMark {
    static func added(to mark: NSImage) -> NSImage {
        let image = NSImage(size: NSSize(width: mark.size.width + 8, height: mark.size.height), flipped: false) { space in
            mark.draw(in: NSRect(origin: .zero, size: mark.size))
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: space.maxX - 6, y: space.midY - 3, width: 6, height: 6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct MeetingMenu: View {
    let model: AppModel

    var body: some View {
        if model.meetings.isRecording {
            if model.meetings.live.isPaused {
                Button("Resume the meeting") { model.meetings.resume() }
            } else {
                Button("Pause the meeting") { model.meetings.pause() }
            }
            Button("Stop the meeting") { Task { await model.meetings.stop() } }
        } else {
            Button("Start a meeting…") { model.windows.show(model, .meetings) }
        }
    }
}

@MainActor
final class MeetingPillController {
    private unowned let model: AppModel
    private var panel: NSPanel?

    init(model: AppModel) { self.model = model }

    func start() {
        withObservationTracking {
            update(isShown: model.meetings.isRecording)
        } onChange: { [weak self] in
            Task { @MainActor in self?.start() }
        }
    }

    private func update(isShown: Bool) {
        guard isShown else {
            panel?.orderOut(nil)
            panel = nil
            return
        }
        guard panel == nil else { return }
        let view = FirstClickView(rootView: MeetingPill(model: model).padding(14).followsAppLanguage().themed(model.settings))
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        view.sizingOptions = [.intrinsicContentSize]
        panel.contentView = view
        let size = view.fittingSize
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrame(NSRect(x: area.maxX - size.width - 6, y: area.maxY - size.height, width: size.width, height: size.height), display: true)
        }
        self.panel = panel
        model.place.float(panel)
    }
}

struct MeetingPill: View {
    let model: AppModel
    var sample: LiveMeeting?

    private var live: LiveMeeting { sample ?? model.meetings.live }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 11) {
                RecordingTime(live: live)
                TrackLevels(live: live, isSmall: true)
                MeetingButtons(model: model, live: live, isRound: true)
            }
            if let warning = live.warning {
                Label { Text(warning) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Palette.warning)
            }
        }
        .foregroundStyle(Palette.ink)
        .lineLimit(1)
        .fixedSize()
        .padding(.leading, 15)
        .padding(.trailing, 10)
        .padding(.vertical, 9)
        .background { RoundedRectangle(cornerRadius: 24).fill(Palette.card).shadow(color: .black.opacity(0.28), radius: 7, y: 4) }
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.ink.faded(0.22)))
        .frame(minWidth: 400, minHeight: 84, alignment: .topTrailing)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Ehki is recording a meeting")
    }
}

extension LiveMeeting {
    var warning: LocalizedStringKey? {
        if isPaused { nil } else if cannotHearOthers { "Cannot hear the others" } else if isMicrophoneSilent { "Your microphone is silent" } else { nil }
    }
}

struct RecordingTime: View {
    let live: LiveMeeting

    var body: some View {
        HStack(spacing: 8) {
            if live.isPaused {
                Image(systemName: "pause.fill").font(.system(size: 11)).foregroundStyle(Palette.dim)
            } else {
                Circle().fill(Palette.danger).frame(width: 10, height: 10)
            }
            Text(verbatim: live.seconds.clock).font(.system(size: 14, weight: .semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(live.isPaused ? Text("Paused") : Text("Recording"))
        .accessibilityValue(Text(verbatim: live.seconds.clock))
    }
}

struct TrackLevels: View {
    let live: LiveMeeting
    var isSmall = false

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: isSmall ? 7 : 14, verticalSpacing: isSmall ? 4 : 8) {
            TrackLevel(track: .me, level: live.me, isSmall: isSmall)
            TrackLevel(track: .others, level: live.others, isSmall: isSmall)
        }
        .opacity(live.isPaused ? 0.35 : 1)
    }
}

private struct TrackLevel: View {
    let track: Track
    let level: Float
    let isSmall: Bool

    private var part: Double { Double(max(0, min(1, (level + 55) / 40))) }

    var body: some View {
        GridRow {
            Text(verbatim: track.name).font(.system(size: isSmall ? 11 : 13)).foregroundStyle(Palette.dim).fixedSize()
            Capsule().fill(Palette.ink.faded(0.12))
                .overlay(alignment: .leading) {
                    GeometryReader { space in
                        Capsule().fill(track == .me ? Palette.arabic : Palette.english).frame(width: max(part > 0 ? space.size.height : 0, space.size.width * part))
                    }
                }
                .frame(width: isSmall ? 62 : nil, height: isSmall ? 6 : 8)
                .animation(.easeOut(duration: 0.1), value: part)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: track.name))
        .accessibilityValue(Text(verbatim: part.formatted(.percent.precision(.fractionLength(0)))))
    }
}

struct MeetingButtons: View {
    let model: AppModel
    let live: LiveMeeting
    var isRound = false

    var body: some View {
        HStack(spacing: 8) {
            if live.isPaused {
                Button("Resume") { model.meetings.resume() }
            } else {
                Button("Pause") { model.meetings.pause() }
            }
            Button("Stop") { Task { await model.meetings.stop() } }.buttonStyle(isRound ? .ehkiRoundMain : .ehkiMain)
        }
        .buttonStyle(isRound ? .ehkiRound : .ehki)
        .disabled(model.meetings.isStopping)
    }
}
