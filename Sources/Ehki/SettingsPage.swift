import EhkiCore
import EhkiLibrary
import ServiceManagement
import SwiftUI

struct SettingsPage: View {
    let model: AppModel

    var body: some View {
        ScrollViewReader { scroll in
            PageView(title: "Settings") {
                SectionTitle("Dictation")
                DictationSettings(model: model)
                SectionTitle("Look")
                LookSettings(settings: model.settings)
                SectionTitle("Listeners")
                ListenerCards(model: model).id("listeners")
                ReadySettings(model: model)
                SectionTitle("Translate")
                TranslationSettings(model: model).id("translation")
                if let iCloud = model.iCloud {
                    SectionTitle(Text(verbatim: "iCloud"))
                    ICloudSettings(model: model, iCloud: iCloud)
                }
                SectionTitle("Privacy and storage")
                PrivacySettings(model: model)
                SectionTitle("About")
                UpdateSettings(model: model, updates: model.updates)
                About(model: model)
            }
            .onChange(of: model.navigation.wantsListeners, initial: true) { _, wants in
                guard wants else { return }
                model.navigation.wantsListeners = false
                DispatchQueue.main.async { scroll.scrollTo("listeners", anchor: .top) }
            }
            .onChange(of: model.navigation.wantsTranslation, initial: true) { _, wants in
                guard wants else { return }
                model.navigation.wantsTranslation = false
                DispatchQueue.main.async { scroll.scrollTo("translation", anchor: .top) }
            }
        }
    }
}

struct Setting<Value: View>: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let detail {
                    Text(detail).font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            value.labelsHidden().fixedSize()
        }
        .frame(minHeight: 24)
    }
}

private struct ReadySettings: View {
    let model: AppModel

    var body: some View {
        @Bindable var settings = model.settings
        if model.isInstalled(.qwenCleo) || model.isInstalled(.cohere) {
            Rows {
                if model.isInstalled(.qwenCleo) {
                    Setting(
                        title: "Keep QwenCleo ready",
                        detail: "It answers faster after a break, and uses about 3 GB of memory all the time. When this is off, it leaves memory after 15 minutes without use."
                    ) {
                        Toggle("Keep QwenCleo ready", isOn: $settings.keepsQwenCleoLoaded).toggleStyle(.switch).tint(Palette.accent)
                    }
                }
                if model.isInstalled(.cohere) {
                    Setting(
                        title: "Keep Cohere 2B ready",
                        detail: "It answers faster after a break, and uses about 2.6 GB of memory all the time. When this is off, it leaves memory after 15 minutes without use."
                    ) {
                        Toggle("Keep Cohere 2B ready", isOn: $settings.keepsCohereLoaded).toggleStyle(.switch).tint(Palette.accent)
                    }
                }
            }
        }
    }
}

private struct DictationSettings: View {
    let model: AppModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginFailed = false

    var body: some View {
        @Bindable var settings = model.settings
        Rows {
            KeysSetting(model: model)
            Setting(title: "Language you speak") {
                Picker("Language you speak", selection: $settings.language) {
                    Text("Detect each time").tag(SpokenLanguage.automatic)
                    Text("Arabic, with English words").tag(SpokenLanguage.arabic)
                    Text("English").tag(SpokenLanguage.english)
                }
            }
            Setting(
                title: "Write English words in English letters",
                detail: "For the words in Ehki’s ready lists. Turn it off to keep them as they were heard. Your own words are always used."
            ) {
                Toggle("Write English words in English letters", isOn: $settings.writesEnglish).toggleStyle(.switch).tint(Palette.accent)
            }
            Setting(title: "Microphone") { MicrophonePicker(model: model) }
            Setting(title: "Ehki’s language", detail: "Changes the next time you open Ehki.") {
                Picker("Ehki’s language", selection: $settings.interfaceLanguage) {
                    Text("Same as the Mac").tag(InterfaceLanguage.system)
                    ForEach(InterfaceLanguage.shipped, id: \.self) { Text(verbatim: $0.ownName).tag($0) }
                }
            }
            Setting(title: "Hide from the Dock", detail: "Ehki stays in the menu bar, even while this window is open.") {
                Toggle("Hide from the Dock", isOn: $settings.hidesFromDock).toggleStyle(.switch).tint(Palette.accent)
                    .onChange(of: settings.hidesFromDock) { model.windows.dockChanged(hides: settings.hidesFromDock) }
            }
            EdgeMarkSetting(choice: model.settings.edgeMark)
            Setting(title: "Open at login", detail: loginFailed ? "macOS did not allow this change." : nil) {
                Toggle("Open at login", isOn: $opensAtLogin).toggleStyle(.switch).tint(Palette.accent).onChange(of: opensAtLogin, changeLogin)
            }
        }
    }

    private func changeLogin() {
        guard opensAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try opensAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginFailed = false
        } catch {
            loginFailed = true
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct PrivacySettings: View {
    let model: AppModel
    @State private var isDeleting = false
    @State private var isShortening = false
    @State private var shorter = HistoryLimit.thirtyDays

    var body: some View {
        HistoryProblem(history: model.history)
        Rows {
            Setting(
                title: "Keep history",
                detail: sharesHistory
                    ? "Only text, encrypted, on this Mac and in your iCloud. Text written in a password field is never kept."
                    : "Only text, encrypted, on this Mac. Text written in a password field is never kept."
            ) {
                Picker("Keep history", selection: Binding(get: { model.settings.historyLimit }, set: { choose($0) })) {
                    Text("Until I delete it").tag(HistoryLimit.forever)
                    Text("1 year").tag(HistoryLimit.year)
                    Text("180 days").tag(HistoryLimit.oneEightyDays)
                    Text("90 days").tag(HistoryLimit.ninetyDays)
                    Text("30 days").tag(HistoryLimit.thirtyDays)
                    Text("Off").tag(HistoryLimit.off)
                }
                .confirmationDialog(question, isPresented: $isShortening) {
                    Button("Delete older dictations", role: .destructive) { model.keepHistory(shorter) }
                } message: {
                    Text("Anything older is deleted now, and cannot be brought back.")
                }
            }
            if model.settings.historyLimit == .off {
                Text("Nothing new is saved. What was saved before stays until you delete it.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim)
            }
            Setting(
                title: "Sound",
                detail: "The last dictation stays in memory until the next one, or 5 minutes, for Undo and Retry. It is never saved to a file."
            ) { EmptyView() }
            Button("Delete all history…") { isDeleting = true }.buttonStyle(.ehkiDanger)
                .confirmationDialog("Delete all history?", isPresented: $isDeleting) {
                    if sharesHistory {
                        Button("Delete from this Mac only", role: .destructive) { model.history.deleteAll() }
                        Button("Delete everywhere", role: .destructive) { model.history.deleteAll(everywhere: true) }
                    } else {
                        Button("Delete all history", role: .destructive) { model.history.deleteAll() }
                    }
                } message: {
                    Text(sharesHistory
                        ? "Everywhere means this Mac, your iCloud, and your other devices that share the history. Your words stay. It cannot be undone."
                        : "Every saved dictation is deleted from this Mac, and so is any older history that was moved aside. Your words stay. It cannot be undone.")
                }
        }
    }

    private var sharesHistory: Bool { model.iCloud?.sharesHistory == true }

    private func choose(_ limit: HistoryLimit) {
        guard limit.mayDelete(after: model.settings.historyLimit) else {
            model.keepHistory(limit)
            return
        }
        shorter = limit
        isShortening = true
    }

    private var question: LocalizedStringKey {
        switch shorter {
        case .ninetyDays: "Keep only the last 90 days?"
        case .oneEightyDays: "Keep only the last 180 days?"
        case .year: "Keep only the last 365 days?"
        default: "Keep only the last 30 days?"
        }
    }
}

private struct UpdateSettings: View {
    let model: AppModel
    @Bindable var updates: Updates

    var body: some View {
        Rows {
            Setting(title: "Check for updates automatically", detail: "Once a day, from GitHub. Nothing is installed without your yes.") {
                Toggle("Check for updates automatically", isOn: $updates.checksByItself).toggleStyle(.switch).tint(Palette.accent)
            }
            Setting(title: "Download updates automatically", detail: "Then Ehki offers to restart. If you do not, it updates the next time you quit it.") {
                Toggle("Download updates automatically", isOn: $updates.downloadsByItself).toggleStyle(.switch).tint(Palette.accent)
            }
            .disabled(!updates.canDownloadByItself)
            if let version = updates.ready {
                Button("Restart to update to Ehki \(version)") { updates.restart() }.buttonStyle(.ehkiSmall).disabled(model.isInUse)
            } else {
                Button("Check for updates…") { updates.check() }.buttonStyle(.ehkiSmall).disabled(!updates.canCheck)
            }
        }
    }
}

struct About: View {
    static let licenses = URL(string: "https://github.com/obadasemary/Ehki/blob/main/THIRD-PARTY.md")!
    let model: AppModel
    @Environment(\.isNarrow) private var isNarrow

    var body: some View {
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            details
            Button("How Ehki works") { model.firstRun.replay() }.buttonStyle(.ehkiSmall)
            Button("Open source licenses") { NSWorkspace.shared.open(Self.licenses) }
            .buttonStyle(.ehkiSmall)
        }
        .card()
    }

    private var details: some View {
        HStack(spacing: 14) {
            AppIcon(size: 52)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Ehki").fontWeight(.semibold)
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .foregroundStyle(Palette.dim)
                }
                if model.iCloud?.isOn == true {
                    Text("What you turned on under iCloud is also kept in your own iCloud. Nobody who makes Ehki can see it.")
                        .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
                }
                Text("Your voice never leaves this Mac. The network is used to download models, to check for updates of Ehki and of the tools you connected and, only if you turn on Write in English, to send text to the translator you chose, unless it works on this Mac.")
                    .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
        }
    }
}
