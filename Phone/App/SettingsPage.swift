import EhkiCore
import SwiftUI

struct SettingsPage: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        PageView(title: "Settings") {
            SectionTitle("Dictation")
            Rows {
                Setting(title: "Language you speak") { LanguagePicker(settings: settings) }
                Setting(
                    title: "Write English words in English letters",
                    detail: "For the words in Ehki’s ready lists. Turn it off to keep them as they were heard. Your own words are always used."
                ) {
                    Toggle("Write English words in English letters", isOn: $settings.writesEnglish).tint(Palette.accent)
                }
                Setting(title: "Ehki’s language") {
                    Picker("Ehki’s language", selection: $settings.interfaceLanguage) {
                        Text("Same as this device").tag(InterfaceLanguage.system)
                        ForEach(InterfaceLanguage.shipped, id: \.self) { Text(verbatim: $0.ownName).tag($0) }
                    }
                }
            }
            SectionTitle("Keyboard")
            KeyboardState(model: model)
            SectionTitle("Look")
            LookSettings(settings: settings)
            SectionTitle("Listeners")
            ListenerChoice(title: "In the Ehki app", selection: $settings.listener, later: AppSettings.laterListeners)
            ListenerChoice(title: "In the keyboard", selection: $settings.keyboardListener, later: [])
            if let iCloud = model.iCloud {
                SectionTitle(Text(verbatim: "iCloud"))
                ICloudSettings(model: model, iCloud: iCloud)
            }
            SectionTitle("Privacy and storage")
            PrivacySettings(model: model)
            SectionTitle("About")
            About(model: model)
        }
    }
}

private struct ListenerChoice: View {
    let title: LocalizedStringKey
    @Binding var selection: Listener
    let later: [Listener]

    var body: some View {
        Rows {
            Text(title).fontWeight(.semibold)
            ForEach(AppSettings.listeners, id: \.self) { listener in
                Button { selection = listener } label: { row(listener, isLater: false) }
                    .buttonStyle(.plain).accessibilityAddTraits(selection == listener ? .isSelected : [])
            }
            ForEach(later, id: \.self) { row($0, isLater: true).opacity(0.6) }
        }
    }

    private func row(_ listener: Listener, isLater: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: listener.name)
                Text(isLater ? "Later. It is big, and will be downloaded only when you ask." : "Fast, and inside Ehki. It works without the internet.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isLater, selection == listener { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct KeyboardState: View {
    let model: AppModel

    var body: some View {
        Rows {
            HStack(spacing: 12) {
                Image(systemName: isReady ? "checkmark.circle.fill" : "keyboard").foregroundStyle(isReady ? Palette.good : Palette.accent)
                Text(text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button("Show me how") { model.navigation.isShowingKeyboardHelp = true }.buttonStyle(.ehkiSmall)
            }
        }
    }

    private var isReady: Bool { model.hasKeyboard && model.keyboardWorks }

    private var text: LocalizedStringKey {
        if !model.hasKeyboard { return "The Ehki keyboard is not added yet." }
        return model.keyboardWorks ? "The keyboard is added and ready." : "The keyboard is added. Allow Full Access, then open it once."
    }
}

private struct About: View {
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    private static let licenses = URL(string: "https://github.com/obadasemary/Ehki/blob/main/THIRD-PARTY.md")!
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MarkView(form: .middle, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ehki").fontWeight(.semibold)
                    Text("Version \(Self.version)")
                        .foregroundStyle(Palette.dim)
                }
            }
            Group {
                if model.iCloud?.isOn == true {
                    Text("What you turned on under iCloud is also kept in your own iCloud. Nobody who makes Ehki can see it.")
                }
                Text("Your voice never leaves this device. The keyboard never uses the internet.")
            }
            .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            Link("Open source licenses", destination: Self.licenses).buttonStyle(.ehkiSmall)
        }
        .card()
    }
}
