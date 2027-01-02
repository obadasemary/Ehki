import EhkiCore
import SwiftUI

struct MicrophonePicker: View {
    let model: AppModel
    var showsName = false

    var body: some View {
        @Bindable var settings = model.settings
        Picker(selection: $settings.microphone) {
            Text("System default").tag(String?.none)
            ForEach(model.place.microphones()) { Text(verbatim: $0.name).tag(Optional($0.id)) }
            if model.isChosenMicrophoneMissing { Text("Not connected").tag(settings.microphone) }
        } label: {
            Text("Microphone")
        } currentValueLabel: {
            if showsName || settings.microphone != nil {
                Text(verbatim: model.microphoneName)
            } else {
                Text("System default")
            }
        }
    }
}

struct MicrophoneLevel: View {
    enum Look { case strip, mark }

    let model: AppModel
    var look = Look.strip

    private struct Listening: Equatable {
        let device: String?
        let isFree: Bool
    }

    var body: some View {
        Group {
            switch look {
            case .strip:
                HStack(spacing: 12) {
                    LevelStrip(levels: model.microphoneCheck.levels)
                    message.font(.system(size: 12)).foregroundStyle(Palette.dim)
                    Spacer(minLength: 0)
                }
            case .mark:
                HStack(spacing: 14) {
                    HearingMark(check: model.microphoneCheck)
                    if model.microphoneCheck.state == .on, model.microphoneCheck.hasHeard {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Ehki hears you").fontWeight(.semibold).foregroundStyle(Palette.good)
                            Text("Say something. The bars move with your voice.").font(.system(size: 12)).foregroundStyle(Palette.dim)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        message.fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .task(id: Listening(device: model.settings.microphone, isFree: model.canListen && !model.session.isBusy)) {
            guard model.canListen, !model.session.isBusy else { return }
            await model.microphoneCheck.listen(to: model.settings.microphone)
        }
    }

    @ViewBuilder
    private var message: some View {
        switch model.microphoneCheck.state {
        case .failed: Text("The microphone did not start").foregroundStyle(Palette.danger)
        case .on where model.microphoneCheck.hasHeard: Text("Ehki hears you").foregroundStyle(Palette.good)
        case .on: Text("Say something. The bars move with your voice.")
        case .starting: Text("Starting…")
        case .off: EmptyView()
        }
    }
}

private struct HearingMark: View {
    let check: MicrophoneCheck
    @Environment(\.themeColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Group {
            if check.state == .on {
                LevelCanvas(level: { Double(check.levels.last?.loudness ?? 0) }) { [colors, reducesMotion] context, space, level in
                    context.fitMark(in: space, reach: MarkForm.middle.reach)
                    let bars = MarkShape.fiveBars.enumerated().map { MarkShape.Bar($1.x, max(1, $1.half * 1.5 * LevelFollower.lift(level, $0))) }
                    MarkForm.middle.draw(colors.mark, in: context, bars: bars, swell: reducesMotion ? 1 : 1 - 0.3 * level)
                }
            } else {
                MarkView(form: .middle, size: 64)
            }
        }
        .frame(width: 64, height: 64)
    }
}
