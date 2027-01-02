import EhkiCore
import EhkiLibrary
import SwiftUI

struct HomePage: View {
    let model: AppModel
    @Environment(\.isNarrow) private var isNarrow

    var body: some View {
        PageScroll {
            VStack(spacing: 2) {
                MarkView(form: .large, size: isNarrow ? 104 : 132, isBroken: model.canListen == false).padding(6).background { Glow() }
                Text("Ehki").font(.system(size: 30, weight: .bold)).accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 2)
            problems
            Result(model: model)
            Rows {
                Setting(title: "Language you speak") { LanguagePicker(settings: model.settings) }
                Setting(title: "Write", detail: model.translation.writesEnglish && model.translation.chosen.isReady ? "Using ChatGPT plan" : nil) { WritePicker(model: model) }
            }
            SectionTitle("Today")
            today
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { SpeakBar(model: model) }
    }

    @ViewBuilder
    private var problems: some View {
        if model.canListen == false {
            Notice(text: Text("Ehki cannot hear you. Allow the microphone.")) { Button("Allow…") { model.openSettings() } }
        }
        if !model.hasKeyboard {
            Notice(text: Text("Add the Ehki keyboard to speak in any app.")) {
                Button("Show me how") { model.navigation.isShowingKeyboardHelp = true }
            }
        }
        if model.words.saveFailed { Notice(Text("Your words could not be saved.")) }
        if model.words.wasDamaged { Notice(Text("Your words file was damaged. A copy of it was kept, and the list starts empty.")) }
        HistoryProblem(history: model.history)
    }

    @ViewBuilder
    private var today: some View {
        let history = model.history
        if !history.today.isEmpty {
            Rows {
                ForEach(history.today) { dictation in
                    DictationRow(dictation: dictation) {
                        Button("Copy", systemImage: model.copied == dictation.text ? "checkmark" : "doc.on.doc") { model.copy(dictation.text) }
                            .labelStyle(.iconOnly).buttonStyle(.ehkiSmall)
                    }
                }
            }
            if history.wordsThisWeek > 0 {
                Button { model.navigation.go(to: .numbers) } label: {
                    HStack(spacing: 5) {
                        Text("\(history.wordsThisWeek) words this week").font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                    }
                    .foregroundStyle(Palette.link)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        } else if history.limit == .off {
            EmptyMessage(
                symbol: "clock.badge.xmark", title: Text("History is off"),
                detail: Text("What you say is written and not kept. You can turn history on in Settings.")
            )
        } else if history.hasLoaded, history.problem == nil {
            EmptyMessage(symbol: "waveform", title: Text("Nothing yet today"), detail: Text(verbatim: model.howToSpeak))
        }
    }
}

private struct Glow: View {
    @Environment(\.themeColors) private var colors
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if contrast != .increased {
            EllipticalGradient(colors: [Color(hex: colors.glow).opacity(0.62), Color(hex: colors.glow).opacity(0)], center: .center).padding(-8)
        }
    }
}

struct LanguagePicker: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Picker("Language you speak", selection: $settings.language) {
            Text("Detect each time").tag(SpokenLanguage.automatic)
            Text("Arabic, with English words").tag(SpokenLanguage.arabic)
            Text("English").tag(SpokenLanguage.english)
        }
        .pickerStyle(.menu)
    }
}

private struct Result: View {
    let model: AppModel

    var body: some View {
        if case let .finished(outcome) = model.session.phase {
            switch outcome {
            case let .written(_, usedBackup):
                if usedBackup { Notice(fallback) }
                TranslationNotice(model: model)
                if let text = model.session.lastText { written(text) }
            case .noSpeech: Notice(Text("No speech heard"))
            case .microphoneFailed: Notice(Text("The microphone did not start"))
            case .listenerFailed:
                Notice(text: Text("Could not turn this into text")) { Button("Try again") { model.session.retry() }.disabled(!model.session.canRetry) }
            case .cancelled: EmptyView()
            }
        }
    }

    private var fallback: Text {
        model.leftWhileWriting
            ? Text("Cohere 2B works only while Ehki is open in front, so TinyASR wrote this")
            : Text("\(Listener.cohere.name) did not answer, so TinyASR wrote this")
    }

    private func written(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Spoken(text).font(.system(size: 17)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { model.copy(text) } label: {
                    Label(model.copied == text ? "Copied" : "Copy", systemImage: model.copied == text ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.ehkiMain)
                ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.ehki)
                if let latest = model.history.latest, latest.text == text {
                    Button("Fix a word") { model.navigation.fix(latest) }.buttonStyle(.ehki)
                }
            }
        }
        .card()
    }
}

struct SpeakBar: View {
    let model: AppModel

    var body: some View {
        let session = model.session!
        HStack(spacing: 12) {
            switch session.phase {
            case .starting, .listening:
                Button("Cancel") { session.cancel() }.buttonStyle(SpeakStyle(isMain: false))
                level
                Button("Done") { session.finish() }.buttonStyle(SpeakStyle(isMain: true))
            case .working:
                Button("Cancel") { session.cancel() }.buttonStyle(SpeakStyle(isMain: false))
                HStack(spacing: 8) {
                    ProgressView()
                    Text(session.isTranslating ? "\(model.translation.namedInPill) is translating…" : "Writing…")
                }
                .frame(maxWidth: .infinity)
            default:
                Button { model.speak() } label: { Label("Speak", systemImage: "mic.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(SpeakStyle(isMain: true))
            }
        }
        .frame(maxWidth: 560, minHeight: 56)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Palette.page)
        .overlay(alignment: .top) { Palette.line.frame(height: 1) }
    }

    private var level: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            VStack(spacing: 2) {
                LevelCanvas(level: { [recorder = model.recorder] in Double(recorder.loudness) }) { context, space, level in
                    context.fitMark(in: space, reach: 20)
                    context.markBars(MarkShape.spoken(level), width: 5, color: MarkInk.color(colors.accent))
                }
                .frame(width: 60, height: 36)
                Text(verbatim: Duration.seconds(model.recorder.seconds).formatted(.time(pattern: .minuteSecond).locale(AppLanguage.locale)))
                    .font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.dim)
            }
            .frame(maxWidth: .infinity)
        }
    }

    @Environment(\.themeColors) private var colors
}

struct SpeakStyle: ButtonStyle {
    let isMain: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 20)
            .frame(minWidth: 88, minHeight: 52)
            .foregroundStyle(isMain ? Palette.page : Palette.ink)
            .background(isMain ? Palette.ink : Palette.card, in: .capsule)
            .overlay(Capsule().strokeBorder(isMain ? .clear : Palette.line))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.capsule)
    }
}
