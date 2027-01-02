import EhkiLibrary
import SwiftUI

struct NumbersPage: View {
    let model: AppModel
    private let showsSum: Bool
    @Environment(\.isNarrow) private var isNarrow

    init(model: AppModel, showsSum: Bool = false) {
        self.model = model
        self.showsSum = showsSum
    }

    private var history: History { model.history }
    private var isShared: Bool { model.iCloud?.sharesNumbers == true }
    private var limit: HistoryLimit { isShared && history.limit != .off ? .forever : history.limit }
    private var offered: [Numbers.Period] { Numbers.Period.offered(with: limit) }
    private var tallies: [Tally] { model.iCloud?.tallies(onlyHere: model.navigation.countsOnlyThisMac) ?? history.tallies }
    private var hasOtherDevices: Bool { isShared && model.iCloud?.totals?.hasOtherDevices == true }
    private var period: Numbers.Period { offered.contains(model.settings.numbersPeriod) ? model.settings.numbersPeriod : offered.last ?? .thirtyDays }

    var body: some View {
        let tallies = tallies
        PageView(title: "Numbers") {
            if isNarrow, !tallies.isEmpty { periodMenu }
        } content: {
            if !isNarrow, !tallies.isEmpty { periods }
            if hasOtherDevices { devices }
            HistoryProblem(history: history)
            if !tallies.isEmpty {
                if history.limit == .off {
                    Notice(text: Text("History is off, so new dictations are not counted. These numbers come from what was kept before.")) {
                        Button("Settings…") { model.navigation.go(to: .settings) }
                    }
                }
                content(Numbers(tallies, period: period, limit: limit, now: history.countedAt, calendar: .current))
            } else if history.hasLoaded, history.problem == nil {
                nothing
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) { _ in history.refresh() }
    }

    private var chosenPeriod: Binding<Numbers.Period> { Binding(get: { period }, set: { model.settings.numbersPeriod = $0 }) }

    private var periodMenu: some View {
        Picker("Period", selection: chosenPeriod) {
            ForEach(offered, id: \.self) { Text($0.title).tag($0) }
        }
        .labelsHidden().fixedSize().pickerStyle(.menu)
    }

    private var devices: some View {
        Segments(
            title: "Counted from", selection: Binding(get: { model.navigation.countsOnlyThisMac }, set: { model.navigation.countsOnlyThisMac = $0 }),
            choices: [(false, Text("All devices")), (true, Text("This Mac"))]
        )
    }

    private var periods: some View {
        ViewThatFits(in: .horizontal) {
            Segments(title: "Period", selection: chosenPeriod, choices: offered.map { ($0, Text($0.title)) }, isWide: true)
            periodMenu
        }
    }

    @ViewBuilder
    private var nothing: some View {
        if history.limit == .off {
            EmptyMessage(
                symbol: "clock.badge.xmark", title: Text("History is off"),
                detail: Text("Numbers are counted from your history. You can turn it on in Settings.")
            )
            Button("Settings…") { model.navigation.go(to: .settings) }.buttonStyle(.ehki)
        } else {
            EmptyMessage(
                symbol: "chart.bar", title: Text("Nothing to count yet"),
                detail: Text("After your first dictation, this page shows how much you wrote, where, and the time it saved.")
                    + Text(verbatim: "\n\n" + model.howToSpeak)
            )
        }
    }

    @ViewBuilder
    private func content(_ numbers: Numbers) -> some View {
        SectionTitle(Text(verbatim: numbers.periodName))
        if numbers.dictations == 0 {
            EmptyMessage(symbol: "chart.bar", title: Text("No dictations in this period"), detail: Text("Choose a longer one above."))
        } else if let measured = numbers.measured {
            TimeSavedCard(numbers: numbers, measured: measured, settings: model.settings, isOpen: showsSum)
        }
        Tiles(numbers: numbers)
        if numbers.dictations >= Numbers.enoughForChart {
            SectionTitle(title("When you wrote", numbers))
            WhenCard(numbers: numbers)
        }
        let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            if showsApps(numbers) {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title("Words by app", numbers))
                    AppsCard(numbers: numbers)
                }
            }
            if let percent = numbers.arabicPercent {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title("Letters written", numbers))
                    LettersCard(arabic: percent)
                }
            }
        }
        VStack(alignment: .leading, spacing: 3) {
            if numbers.dictations > 0, numbers.dictations < Numbers.enoughForChart { Text("The chart appears after 10 dictations.") }
            if numbers.dictations > 0, numbers.measured == nil {
                Text("Time saved and speaking speed are measured from new dictations only.")
            }
            if isShared {
                Text("The totals of each day are kept in your iCloud, so they stay when older history is removed. Apps and hours are counted only from the history on this Mac.")
            } else {
                Text("Counted on this Mac, from the history you keep. What you delete is no longer counted. Nothing is sent.")
            }
        }
        .font(.system(size: 12)).foregroundStyle(Palette.dim).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 2)
        .padding(.top, 4)
    }

    private func showsApps(_ numbers: Numbers) -> Bool {
        #if os(macOS)
        !numbers.apps.isEmpty
        #else
        numbers.apps.contains { $0.name != nil }
        #endif
    }

    private func title(_ name: LocalizedStringKey, _ numbers: Numbers) -> Text {
        Text(name) + Text(verbatim: " · ") + Text(verbatim: numbers.periodName)
    }
}

private struct TimeSavedCard: View {
    let numbers: Numbers
    let measured: Numbers.Measured
    @Bindable var settings: AppSettings
    @State var isOpen: Bool

    var body: some View {
        let saved = measured.saved(at: settings.typingSpeed)
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Time saved").font(.system(size: 12)).foregroundStyle(Palette.dim)
                if saved >= 60 {
                    Text(verbatim: saved.longTime).font(.system(size: 32, weight: .bold).monospacedDigit())
                } else {
                    Text(saved > 0 ? "Less than a minute" : "None. At your typing speed, typing is as quick.").fontWeight(.semibold)
                }
                Text("Compared with typing at \(settings.typingSpeed.plain) words a minute.")
                Text("From \(measured.dictations.plain) of \(numbers.dictations.plain) dictations, measured since \(measured.since.shortDay).")
            }
            .accessibilityElement(children: .combine)
            Button { isOpen.toggle() } label: {
                HStack(spacing: 5) {
                    Text("How this is counted")
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                }
            }
            .buttonStyle(.ehkiSmall)
            .padding(.top, 2)
            if isOpen { sum(saved) }
        }
        .font(.system(size: 13))
        .card()
    }

    private func sum(_ saved: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            line(Text("Typing these words (\(measured.words.plain))"), measured.typing(at: settings.typingSpeed).exactTime)
            line(Text("Speaking"), "− " + measured.speaking.exactTime)
            line(Text("Waiting for the text"), "− " + measured.waiting.exactTime)
            Palette.line.frame(height: 1)
            line(Text("Time saved"), saved.exactTime).fontWeight(.semibold)
            HStack(spacing: 6) {
                Text("Your typing speed").frame(maxWidth: .infinity, alignment: .leading)
                TextField("Your typing speed", value: speed, format: .number.grouping(.never).locale(AppLanguage.locale))
                    .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.center).frame(width: 52)
                Stepper("Your typing speed", value: speed, in: Numbers.typingSpeeds, step: 5).labelsHidden()
                Text("words a minute").foregroundStyle(Palette.dim)
            }
            .padding(.top, 4)
        }
        .padding(12)
        .inset()
    }

    private var speed: Binding<Int> {
        Binding(
            get: { settings.typingSpeed },
            set: { settings.typingSpeed = min(max($0, Numbers.typingSpeeds.lowerBound), Numbers.typingSpeeds.upperBound) }
        )
    }

    private func line(_ name: Text, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            name
            Spacer(minLength: 12)
            Text(verbatim: value).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Tiles: View {
    let numbers: Numbers

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 126), spacing: 10, alignment: .top)], spacing: 10) {
            if numbers.dictations > 0 {
                tile("Words written", numbers.words.plain)
                tile("Dictations", numbers.dictations.plain)
            }
            if let speed = numbers.measured?.wordsPerMinute {
                tile("Speaking speed", speed.plain, [String(localized: "words a minute", bundle: AppLanguage.bundle)])
            }
            if let streak = numbers.streak { days(streak) }
        }
    }

    private func days(_ streak: Numbers.Streak) -> some View {
        let best = String(localized: "Best: \(length(streak.best, streak.bestMayBeLonger))", bundle: AppLanguage.bundle)
        let since = String(localized: "Since \(streak.since.shortDay)", bundle: AppLanguage.bundle)
        return if let current = streak.current {
            tile(
                "Days in a row", current > 0 ? length(current, streak.currentMayBeLonger) : String(localized: "None now", bundle: AppLanguage.bundle),
                [current > 0 && !streak.includesToday ? String(localized: "Up to yesterday", bundle: AppLanguage.bundle) : nil, best, since].compactMap(\.self), names: false
            )
        } else {
            tile("Most days in a row", length(streak.best, streak.bestMayBeLonger), [since, String(localized: "Not counted while history is off", bundle: AppLanguage.bundle)], names: false)
        }
    }

    private func length(_ days: Int, _ mayBeLonger: Bool) -> String {
        mayBeLonger ? String(localized: "\(days.days) or more", bundle: AppLanguage.bundle) : days.days
    }

    private func tile(_ name: LocalizedStringKey, _ value: String, _ details: [String] = [], names period: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).font(.system(size: 12)).foregroundStyle(Palette.dim)
            Text(verbatim: value).font(.system(size: 21, weight: .bold).monospacedDigit())
            ForEach(details, id: \.self) { Text(verbatim: $0).font(.system(size: 12)).foregroundStyle(Palette.dim) }
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
        .card(padding: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name) + Text(verbatim: ": " + ([value] + details + (period ? [numbers.periodName] : [])).joinedForSpeech))
    }
}

private struct WhenCard: View {
    let numbers: Numbers
    @Environment(\.isNarrow) private var isNarrow
    private static let height = 110.0

    var body: some View {
        let most = max(1, numbers.bars.map(\.words).max() ?? 1)
        let highest = numbers.bars.firstIndex { $0.words == most }
        let labelled = max(1, Int((Double(numbers.bars.count) / (isNarrow && numbers.bars.count > 7 ? 5 : 7)).rounded(.up)))
        VStack(alignment: .leading, spacing: 12) {
            Text(unit).font(.system(size: 12)).foregroundStyle(Palette.dim)
            HStack(alignment: .bottom, spacing: numbers.bars.count > 40 ? 1 : 3) {
                ForEach(Array(numbers.bars.enumerated()), id: \.element.start) { index, bar in
                    column(
                        bar, most: most, showsValue: bar.words > 0 && (numbers.bars.count <= 7 || index == highest),
                        name: index % labelled == 0 ? bar.axisName(numbers.barUnit, of: numbers.bars.count) : "",
                        side: numbers.bars.count <= 7 ? .center : index == 0 ? .leading : index == numbers.bars.count - 1 ? .trailing : .center
                    )
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(unit))
            if numbers.busiestHour != nil { busiest }
        }
        .card()
    }

    private func column(_ bar: Numbers.Bar, most: Int, showsValue: Bool, name: String, side: Alignment) -> some View {
        let corner = numbers.bars.count > 31 ? 2.0 : 5
        return VStack(spacing: 4) {
            small(showsValue ? bar.words.plain : "")
            UnevenRoundedRectangle(topLeadingRadius: corner, topTrailingRadius: corner)
                .fill(bar.words > 0 ? Palette.accent : Palette.line)
                .frame(maxWidth: 40).frame(height: bar.words > 0 ? max(4, Self.height * Double(bar.words) / Double(most)) : 2)
            small(name, side)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .help(Text(verbatim: bar.fullName(numbers.barUnit) + "\n" + spokenCount(bar.words, bar.dictations)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [bar.fullName(numbers.barUnit), spokenCount(bar.words, bar.dictations)].joinedForSpeech))
    }

    private func small(_ text: String, _ side: Alignment = .center) -> some View {
        Color.clear.frame(height: 13).overlay(alignment: side) {
            Text(verbatim: text).font(.system(size: 10)).monospacedDigit().foregroundStyle(Palette.dim).fixedSize()
        }
    }

    private var unit: LocalizedStringKey {
        switch numbers.barUnit {
        case .hour: "Words in each hour"
        case .weekOfYear: "Words in each week"
        case .month: "Words in each month"
        case .year: "Words in each year"
        default: "Words on each day"
        }
    }

    private var busiest: some View {
        VStack(spacing: 6) {
            Palette.line.frame(height: 1)
            if let weekday = numbers.busiestWeekday { fact("Busiest day of the week", weekday.weekdayName) }
            if let hour = numbers.busiestHour { fact("Busiest hour", hour.hourName) }
        }
        .font(.system(size: 13))
    }

    private func fact(_ name: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(Palette.dim)
            Spacer(minLength: 12)
            Text(verbatim: value)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AppsCard: View {
    let numbers: Numbers
    private static let shown = 5

    var body: some View {
        let most = max(1, numbers.apps.first?.words ?? 1)
        let rest = numbers.apps.dropFirst(Self.shown)
        VStack(spacing: 11) {
            ForEach(Array(numbers.apps.prefix(Self.shown).enumerated()), id: \.offset) { _, app in
                row(app.name ?? String(localized: "Unknown app", bundle: AppLanguage.bundle), app.words, app.dictations, share: Double(app.words) / Double(most))
            }
            if !rest.isEmpty {
                row(String(localized: "Other apps", bundle: AppLanguage.bundle), rest.reduce(0) { $0 + $1.words }, rest.reduce(0) { $0 + $1.dictations }, share: nil)
            }
        }
        .card()
    }

    private func row(_ name: String, _ words: Int, _ dictations: Int, share: Double?) -> some View {
        VStack(spacing: 5) {
            HStack {
                Spoken(name).lineLimit(1)
                Spacer(minLength: 12)
                Text(verbatim: words.plain).monospacedDigit().foregroundStyle(Palette.dim)
            }
            .font(.system(size: 13))
            if let share { ShareBar(parts: [(Palette.accent, share), (Palette.ink.faded(0.12), 1 - share)]) }
        }
        .help(Text(verbatim: spokenCount(words, dictations)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [name, spokenCount(words, dictations)].joinedForSpeech))
    }
}

private struct LettersCard: View {
    let arabic: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ShareBar(parts: [(Palette.arabic, Double(arabic) / 100), (Palette.english, Double(100 - arabic) / 100)], height: 12, gap: 2)
            VStack(alignment: .leading, spacing: 5) {
                name(Text("Arabic: \(arabic.percent)"), Palette.arabic)
                name(Text("English: \((100 - arabic).percent)"), Palette.english)
            }
            .font(.system(size: 13))
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func name(_ text: Text, _ color: ThemeColor) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10).accessibilityHidden(true)
            text
        }
    }
}

private struct ShareBar: View {
    let parts: [(color: ThemeColor, share: Double)]
    var height = 6.0
    var gap = 0.0

    var body: some View {
        GeometryReader { space in
            let shown = parts.filter { $0.share > 0 }
            let width = max(0, space.size.width - gap * Double(shown.count - 1))
            HStack(spacing: gap) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, part in
                    Rectangle().fill(part.color).frame(width: width * part.share)
                }
            }
            .frame(maxHeight: .infinity)
            .clipShape(.capsule)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

private func spokenCount(_ words: Int, _ dictations: Int) -> String {
    [String(localized: "Words: \(words.plain)", bundle: AppLanguage.bundle), String(localized: "Dictations: \(dictations.plain)", bundle: AppLanguage.bundle)].joinedForSpeech
}

extension Numbers.Period {
    var title: LocalizedStringKey {
        switch self {
        case .today: "Today"
        case .sevenDays: "7 days"
        case .thirtyDays: "30 days"
        case .ninetyDays: "90 days"
        case .oneEightyDays: "180 days"
        case .year: "1 year"
        case .all: "All time"
        }
    }
}

extension Numbers {
    var periodName: String {
        switch period {
        case .today: String(localized: "Today", bundle: AppLanguage.bundle)
        case .sevenDays: String(localized: "Last 7 days", bundle: AppLanguage.bundle)
        case .thirtyDays: String(localized: "Last 30 days", bundle: AppLanguage.bundle)
        case .ninetyDays: String(localized: "Last 90 days", bundle: AppLanguage.bundle)
        case .oneEightyDays: String(localized: "Last 180 days", bundle: AppLanguage.bundle)
        case .year: String(localized: "Last 365 days", bundle: AppLanguage.bundle)
        case .all: String(localized: "Since \(start.shortDay)", bundle: AppLanguage.bundle)
        }
    }
}

extension Numbers.Bar {
    private var day: Date.FormatStyle { Date.FormatStyle(locale: AppLanguage.locale) }

    func fullName(_ unit: Calendar.Component) -> String {
        let range = Date.IntervalFormatStyle(locale: AppLanguage.locale)
        return switch unit {
        case .hour: (start..<end).formatted(range.hour())
        case .weekOfYear: (start..<(end - 1)).formatted(range.day().month(.abbreviated).year())
        case .month: start.formatted(day.month(.wide).year())
        case .year: start.formatted(day.year())
        default: start.formatted(day.weekday(.wide).day().month(.wide))
        }
    }

    func axisName(_ unit: Calendar.Component, of count: Int) -> String {
        switch unit {
        case .hour: start.formatted(day.hour())
        case .weekOfYear: start.formatted(day.day().month(.abbreviated))
        case .month: start.formatted(count > 12 ? day.month(.abbreviated).year(.twoDigits) : day.month(.abbreviated))
        case .year: start.formatted(day.year())
        default: start.formatted(count > 7 ? day.day().month(.abbreviated) : day.weekday(.abbreviated))
        }
    }
}

extension Date {
    fileprivate var shortDay: String {
        formatted(Date.FormatStyle(locale: AppLanguage.locale).day().month(.abbreviated).year())
    }
}

extension Int {
    var plain: String { formatted(.number.locale(AppLanguage.locale)) }
    fileprivate var percent: String { formatted(.percent.locale(AppLanguage.locale)) }
    fileprivate var days: String { Duration.seconds(self * 86_400).formatted(.units(allowed: [.days], width: .wide).locale(AppLanguage.locale)) }
    fileprivate var longTime: String {
        Duration.seconds(self - self % 60).formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(AppLanguage.locale))
    }
    fileprivate var exactTime: String {
        Duration.seconds(self).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated).locale(AppLanguage.locale))
    }
    fileprivate var weekdayName: String {
        var calendar = Calendar.current
        calendar.locale = AppLanguage.locale
        return calendar.standaloneWeekdaySymbols[self - 1]
    }
    fileprivate var hourName: String {
        let start = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0)) + Double(self) * 3600
        return (start..<(start + 3600)).formatted(Date.IntervalFormatStyle(locale: AppLanguage.locale).hour())
    }
}

extension [String] {
    fileprivate var joinedForSpeech: String { joined(separator: AppLanguage.isArabic ? "، " : ", ") }
}
