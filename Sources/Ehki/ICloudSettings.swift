import EhkiSync
import SwiftUI

struct ICloudSettings: View {
    let model: AppModel
    let iCloud: ICloud

    var body: some View {
        if iCloud.status.wasOtherAccount {
            Notice(Text("This Mac uses another iCloud account now, so iCloud was turned off in Ehki. Nothing was sent to the new account."))
        }
        Rows {
            ICloudPart(
                iCloud: iCloud, zone: .shared, title: "Words, settings and numbers",
                detail: "Your words, your choices and the totals of each day. They go to your own iCloud, with no Ehki account.", hasOld: false
            )
            ICloudPart(
                iCloud: iCloud, zone: .history, title: "Dictation history",
                detail: "The text of your dictations, sealed with a key that only your devices have, in iCloud Keychain.", hasOld: model.history.latest != nil
            )
            #if os(macOS)
            ICloudPart(
                iCloud: iCloud, zone: .meetings, title: "Meetings",
                detail: "The written text and the notes of your meetings, with who spoke and when. Sealed like the history. Never the sound.",
                hasOld: model.meetings.all.contains { $0.stage == .ready }
            )
            #endif
            Text("The sound and the speech models are never sent. They stay on this Mac.")
                .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ICloudPart: View {
    let iCloud: ICloud
    let zone: CloudZone
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let hasOld: Bool
    @State private var isAskingOld = false
    @State private var isTurningOff = false
    @State private var isGoingOn = false

    private var part: SyncStatus.Part { iCloud.status.part(zone) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Setting(title: title, detail: detail) {
                Toggle(title, isOn: Binding(get: { part != .off }, set: { change($0) })).toggleStyle(.switch).tint(Palette.accent)
            }
            .confirmationDialog(zone == .meetings ? "Send the meetings you already have?" : "Send the history you already have?", isPresented: $isAskingOld) {
                Button("Send all of it") { turnOn() }
                Button(zone == .meetings ? "Only new meetings" : "Only new dictations") { turnOn(sendsOld: false) }
            } message: {
                Text("What is already in your iCloud comes to this Mac either way.")
            }
            .confirmationDialog("Keep the copy in iCloud?", isPresented: $isTurningOff) {
                Button("Turn off and keep it") { iCloud.turnOff(zone, erasing: false) }
                Button("Turn off and delete it from iCloud", role: .destructive) { iCloud.turnOff(zone, erasing: true) }
            } message: {
                Text("What is on your Macs stays either way. Without the copy, deleting Ehki’s data here loses it.")
            }
            if let line = ICloudLine(iCloud.status, zone) { line }
            actions
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch part {
        case .missingFromCloud:
            HStack {
                Button("Send it again") { iCloud.sendAgain(zone) }
                Button("Turn off") { iCloud.turnOff(zone, erasing: false) }
            }
            .buttonStyle(.ehkiSmall)
        case .waitingForKey:
            Button("Go on without it…") { isGoingOn = true }.buttonStyle(.ehkiSmall)
                .confirmationDialog("Go on without the old key?", isPresented: $isGoingOn) {
                    Button("Go on without it") { iCloud.goOnWithoutKey() }
                } message: {
                    Text("New text is sealed with a new key. What is already in iCloud stays there, and opens if the old key arrives.")
                }
        default: EmptyView()
        }
    }

    private func change(_ isOn: Bool) {
        if !isOn { isTurningOff = true } else if hasOld { isAskingOld = true } else { turnOn() }
    }

    private func turnOn(sendsOld: Bool = true) { Task { await iCloud.turnOn([zone], sendsOld: sendsOld) } }
}

struct ICloudLine: View {
    private let text: LocalizedStringKey
    private let symbol: String
    private let isProblem: Bool

    init?(_ status: SyncStatus, _ zone: CloudZone) {
        switch status.part(zone) {
        case .off:
            guard status.isErasing.contains(zone) else { return nil }
            (text, symbol, isProblem) = ("Deleting the copy in iCloud. It goes on by itself when there is a connection.", "clock", false)
        case .upToDate: (text, symbol, isProblem) = ("Up to date", "checkmark.icloud", false)
        case .waiting where status.isLooking: (text, symbol, isProblem) = ("Looking in iCloud…", "arrow.triangle.2.circlepath.icloud", false)
        case .waiting: (text, symbol, isProblem) = ("Waiting. It goes on by itself when iCloud can be reached.", "clock", false)
        case .signedOut:
            (text, symbol, isProblem) = ("Off, because this Mac is signed out of iCloud. Sign in from System Settings.", "icloud.slash", true)
        case .full: (text, symbol, isProblem) = ("Your iCloud is full. New changes stay on this Mac until there is space.", "exclamationmark.icloud", true)
        case .keychainOff:
            (text, symbol, isProblem) = (
                "Off, because iCloud Keychain is off. Turn on Passwords & Keychain in the iCloud settings of this Mac.", "key.slash", true
            )
        case .waitingForKey: (text, symbol, isProblem) = ("Waiting for your key from iCloud Keychain. It can take a few minutes.", "key", false)
        case .missingFromCloud:
            (text, symbol, isProblem) = ("The copy is no longer in iCloud. Nothing was deleted from this Mac.", "exclamationmark.icloud", true)
        }
    }

    var body: some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol).accessibilityHidden(true) }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isProblem ? Palette.warning : Palette.link)
    }
}

struct ICloudStep: View {
    let model: AppModel
    let iCloud: ICloud
    @State private var sharesWords = true
    @State private var sharesHistory = true
    #if os(macOS)
    @State private var sharesMeetings = true
    #else
    private let sharesMeetings = false
    #endif
    @State private var hasAsked: Bool

    init(model: AppModel, iCloud: ICloud) {
        self.model = model
        self.iCloud = iCloud
        _hasAsked = State(initialValue: iCloud.isOn || iCloud.isTurningOn)
    }

    var body: some View {
        VStack(spacing: 0) {
            PageView(title: "Keep a copy in your iCloud?") {
                Text("If Ehki or its data is ever deleted from this Mac, what you choose here comes back. If you used Ehki before, it comes back now.")
                    .fixedSize(horizontal: false, vertical: true)
                Rows {
                    row(
                        "Words, settings and numbers", "Your words, your choices and the totals of each day. They go to your own iCloud, with no Ehki account.",
                        $sharesWords, .shared
                    )
                    row(
                        "Dictation history", "The text of your dictations, sealed with a key that only your devices have, in iCloud Keychain.",
                        $sharesHistory, .history
                    )
                    #if os(macOS)
                    row(
                        "Meetings", "The written text and the notes of your meetings, with who spoke and when. Sealed like the history. Never the sound.",
                        $sharesMeetings, .meetings
                    )
                    #endif
                }
                if hasAsked, !iCloud.isTurningOn, iCloud.isOn { found }
                Text("The sound and the speech models are never sent. You can change this later in Settings.")
                    .font(.system(size: 13)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 628, maxHeight: .infinity)
            .padding(.top, 20)
            Palette.line.frame(height: 1)
            buttons.padding(.horizontal, 22).padding(.vertical, 13)
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ isOn: Binding<Bool>, _ zone: CloudZone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Setting(title: title, detail: detail) {
                Toggle(title, isOn: isOn).toggleStyle(.switch).tint(Palette.accent).disabled(hasAsked)
            }
            if hasAsked, let line = ICloudLine(iCloud.status, zone) { line }
        }
    }

    @ViewBuilder
    private var found: some View {
        let (words, dictations, meetings) = (iCloud.status.restoredWords, iCloud.status.restoredDictations, iCloud.status.restoredMeetings)
        if words > 0 || dictations > 0 || meetings > 0 {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your data is back").fontWeight(.semibold)
                    #if os(macOS)
                    Text("Words: \(words.plain). Dictations: \(dictations.plain). Meetings: \(meetings.plain).").foregroundStyle(Palette.dim)
                    #else
                    Text("Words: \(words.plain). Dictations: \(dictations.plain).").foregroundStyle(Palette.dim)
                    #endif
                }
            } icon: {
                Image(systemName: "checkmark.icloud").foregroundStyle(Palette.accent)
            }
            .card()
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack {
            if hasAsked {
                Spacer()
                Button("Continue") { model.firstRun.answerICloud() }.buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction)
            } else {
                Button("Back") { model.firstRun.chooseLookAgain() }.buttonStyle(.ehki)
                Spacer()
                Button("Not now") { model.firstRun.answerICloud() }.buttonStyle(.ehki)
                Button("Turn on iCloud", action: turnOn).buttonStyle(.ehkiMain).keyboardShortcut(.defaultAction).disabled(!sharesWords && !sharesHistory && !sharesMeetings)
            }
        }
    }

    private func turnOn() {
        hasAsked = true
        let zones = Set([sharesWords ? CloudZone.shared : nil, sharesHistory ? .history : nil, sharesMeetings ? .meetings : nil].compactMap(\.self))
        Task { await iCloud.turnOn(zones) }
    }
}
