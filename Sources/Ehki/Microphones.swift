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

struct KeyPicker: View {
    let model: AppModel

    var body: some View {
        Menu {
            ForEach(HoldKeyChoice.allCases, id: \.self) { key in
                Toggle(key.title, isOn: Binding(get: { model.settings.holdKeys.contains(key) }, set: { model.use(key, $0) }))
                    .disabled(model.settings.holdKeys == [key])
            }
        } label: {
            Text(verbatim: HoldKeyChoice.title(of: model.settings.holdKeys))
        }
        .accessibilityLabel("Keys for speaking")
    }
}

struct KeyStylePicker: View {
    let model: AppModel

    var body: some View {
        Picker("How to start", selection: Binding(get: { model.settings.keyStyle }, set: { model.choose($0) })) {
            Text("Hold while speaking").tag(HoldKey.Style.hold)
            Text("Press to start and stop").tag(HoldKey.Style.press)
        }
    }
}

struct MicrophoneLevel: View {
    let model: AppModel

    private struct Listening: Equatable {
        let device: String?
        let isFree: Bool
    }

    var body: some View {
        HStack(spacing: 12) {
            LevelStrip(levels: model.microphoneCheck.levels)
            message.font(.system(size: 12)).foregroundStyle(Palette.dim)
            Spacer(minLength: 0)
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
