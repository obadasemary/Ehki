import EhkiCore
import SwiftUI

struct AccessibilityPanelView: View {
    static let width: CGFloat = 330

    let firstRun: FirstRun
    let onSize: (CGSize) -> Void

    private var help: AccessibilityGuide.Help? {
        if case let .waiting(help) = firstRun.access.state { help } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Turn on the switch beside Ehki").font(.system(size: 15, weight: .bold))
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            example
            status
            if firstRun.access.isWaiting {
                if firstRun.expectsMessage, help == nil { detail("If macOS shows a message, open System Settings from it.") }
                advice
                actions
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 16)
        .frame(width: Self.width, alignment: .leading)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.background.ignoresSafeArea())
        .foregroundStyle(Palette.ink)
        .font(.system(size: 13))
    }

    private var example: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 26, height: 26)
            Text("Ehki").fontWeight(.medium)
            Spacer()
            Capsule().fill(firstRun.access.isWaiting ? Palette.dim.opacity(0.45) : Palette.on).frame(width: 34, height: 20)
                .overlay(alignment: firstRun.access.isWaiting ? .leading : .trailing) { Circle().fill(.white).padding(2) }
        }
        .card(padding: 10)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var status: some View {
        if firstRun.access.isWaiting {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for the switch…")
            }
        } else {
            Label("Allowed", systemImage: "checkmark.circle.fill").fontWeight(.semibold).foregroundStyle(Palette.good)
        }
    }

    @ViewBuilder
    private var advice: some View {
        switch help {
        case .notInList:
            detail("Drag Ehki from Finder into the list, or press + under the list and choose Ehki.")
            Button("Show Ehki in Finder") { firstRun.showInFinder() }.buttonStyle(.ehkiSmall)
        case .alreadyOn:
            detail("If the switch is already on, turn it off, then on again. If nothing changes, remove Ehki with −, then add it with +.")
        case nil: EmptyView()
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button("Open System Settings") { firstRun.openAccessibilitySettings() }
            if help != .notInList { Button("It is not in the list") { firstRun.help(.notInList) } }
            if help != .alreadyOn { Button("It is already on") { firstRun.help(.alreadyOn) } }
        }
        .buttonStyle(.ehkiSmall)
    }

    private func detail(_ text: LocalizedStringKey) -> some View {
        Text(text).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
    }
}

struct KeysNotice: View {
    let model: AppModel

    var body: some View {
        Notice(text: Text("Accessibility is on, but Ehki cannot notice your key. Reopen Ehki.")) {
            Button("Reopen Ehki") { model.place.reopen() }
        }
    }
}
