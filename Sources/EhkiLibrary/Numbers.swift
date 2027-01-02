import Foundation

public struct Numbers: Equatable, Sendable {
    public enum Period: String, CaseIterable, Sendable {
        case today
        case sevenDays
        case thirtyDays
        case ninetyDays
        case oneEightyDays
        case year
        case all

        public var days: Int? {
            switch self {
            case .today: 1
            case .sevenDays: 7
            case .thirtyDays: 30
            case .ninetyDays: 90
            case .oneEightyDays: 180
            case .year: 365
            case .all: nil
            }
        }

        public static func offered(with limit: HistoryLimit) -> [Period] {
            guard let kept = limit.days else { return allCases }
            return allCases.filter { $0.days.map { $0 <= kept } ?? false }
        }
    }

    public struct App: Equatable, Sendable {
        public let name: String?
        public let words: Int
        public let dictations: Int
    }

    public struct Bar: Equatable, Sendable {
        public let start: Date
        public let end: Date
        public var words = 0
        public var dictations = 0
    }

    public struct Measured: Equatable, Sendable {
        public let dictations: Int
        public let words: Int
        public let speaking: Int
        public let waiting: Int
        public let since: Date

        public var wordsPerMinute: Int? {
            speaking >= Numbers.enoughSpeaking ? Int((Double(words) * 60 / Double(speaking)).rounded()) : nil
        }

        public func typing(at wordsPerMinute: Int) -> Int {
            Int((Double(words) * 60 / Double(max(1, wordsPerMinute))).rounded())
        }

        public func saved(at wordsPerMinute: Int) -> Int {
            max(0, typing(at: wordsPerMinute) - speaking - waiting)
        }
    }

    public struct Streak: Equatable, Sendable {
        public let current: Int?
        public let currentMayBeLonger: Bool
        public let includesToday: Bool
        public let best: Int
        public let bestMayBeLonger: Bool
        public let since: Date
    }

    public static let typingSpeeds = 5...250
    public static let enoughForChart = 10
    static let enoughSpeaking = 30

    public let period: Period
    public let start: Date
    public let words: Int
    public let dictations: Int
    public let arabicLetters: Int
    public let englishLetters: Int
    public let apps: [App]
    public let barUnit: Calendar.Component
    public let bars: [Bar]
    public let busiestWeekday: Int?
    public let busiestHour: Int?
    public let measured: Measured?
    public let streak: Streak?

    public var arabicPercent: Int? {
        let all = arabicLetters + englishLetters
        guard all > 0 else { return nil }
        let share = Int((Double(arabicLetters) * 100 / Double(all)).rounded())
        return min(englishLetters > 0 ? 99 : 100, max(arabicLetters > 0 ? 1 : 0, share))
    }

    public init(_ tallies: [Tally], period: Period, limit: HistoryLimit, now: Date, calendar: Calendar) {
        let tallies = tallies.sorted { $0.date < $1.date }
        let today = calendar.dayStart(now)
        let tomorrow = calendar.nextDay(today)
        let oldest = calendar.dayStart(tallies.first?.date ?? now)
        let start = period.days.map { calendar.day($0 - 1, before: today) } ?? min(oldest, today)
        let end = period == .all ? max(tomorrow, tallies.last.map { calendar.nextDay(calendar.dayStart($0.date)) } ?? tomorrow) : tomorrow
        let counted = tallies.filter { $0.date >= start && $0.date < end }
        let hourly = counted.filter { !$0.isWholeDay }
        let isEnough = counted.reduce(0) { $0 + $1.dictations } >= Self.enoughForChart

        self.period = period
        self.start = start
        words = counted.reduce(0) { $0 + $1.words }
        dictations = counted.reduce(0) { $0 + $1.dictations }
        arabicLetters = counted.reduce(0) { $0 + $1.arabicLetters }
        englishLetters = counted.reduce(0) { $0 + $1.englishLetters }
        apps = Self.apps(counted)
        barUnit = Self.unit(for: period, from: start, to: end, calendar)
        bars = Self.bars(barUnit == .hour ? hourly : counted, unit: barUnit, from: start, to: end, calendar)
        busiestWeekday = isEnough && period != .today ? Self.busiest(counted) { calendar.component(.weekday, from: $0) } : nil
        busiestHour = isEnough ? Self.busiest(hourly) { calendar.component(.hour, from: $0) } : nil
        measured = Self.measured(counted, since: tallies.first { $0.speakingTime != nil && $0.waitingTime != nil }?.date)
        streak = Self.streak(tallies, limit: limit, today: today, calendar)
    }

    private static func apps(_ tallies: [Tally]) -> [App] {
        var found: [String: (name: String?, words: Int, dictations: Int)] = [:]
        for tally in tallies where !tally.isWholeDay {
            let before = found[tally.appBundleID ?? tally.appName ?? ""]
            found[tally.appBundleID ?? tally.appName ?? ""] = (
                tally.appName ?? before?.name, (before?.words ?? 0) + tally.words, (before?.dictations ?? 0) + tally.dictations
            )
        }
        return found.values.map { App(name: $0.name, words: $0.words, dictations: $0.dictations) }
            .sorted { ($0.words, $0.dictations, $1.name ?? "") > ($1.words, $1.dictations, $0.name ?? "") }
    }

    private static func unit(for period: Period, from start: Date, to end: Date, _ calendar: Calendar) -> Calendar.Component {
        switch period {
        case .today: return .hour
        case .sevenDays, .thirtyDays: return .day
        case .ninetyDays, .oneEightyDays: return .weekOfYear
        case .year: return .month
        case .all:
            let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
            return days <= 31 ? .day : days <= 183 ? .weekOfYear : days <= 1830 ? .month : .year
        }
    }

    private static func bars(_ tallies: [Tally], unit: Calendar.Component, from start: Date, to end: Date, _ calendar: Calendar) -> [Bar] {
        var bars: [Bar] = []
        var next = tallies.startIndex
        var start = unit == .hour ? start : calendar.dateInterval(of: unit, for: start)?.start ?? start
        while start < end {
            let following = unit == .hour ? start + 3600 : calendar.dateInterval(of: unit, for: start)?.end ?? end
            var bar = Bar(start: start, end: following > start ? following : end)
            while next < tallies.endIndex, tallies[next].date < bar.end {
                bar.words += tallies[next].words
                bar.dictations += tallies[next].dictations
                next += 1
            }
            bars.append(bar)
            start = bar.end
        }
        return bars
    }

    private static func busiest(_ tallies: [Tally], by part: (Date) -> Int) -> Int? {
        var words: [Int: Int] = [:]
        for tally in tallies { words[part(tally.date), default: 0] += tally.words }
        return words.filter { $0.value > 0 }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    private static func measured(_ tallies: [Tally], since: Date?) -> Measured? {
        var (dictations, words, speaking, waiting) = (0, 0, 0.0, 0.0)
        for tally in tallies {
            guard let spoke = tally.speakingTime, let waited = tally.waitingTime else { continue }
            dictations += tally.measuredDictations
            words += tally.spokenWords
            speaking += spoke
            waiting += waited
        }
        guard dictations > 0, let since else { return nil }
        return Measured(dictations: dictations, words: words, speaking: Int(speaking.rounded()), waiting: Int(waiting.rounded()), since: since)
    }

    private static func streak(_ tallies: [Tally], limit: HistoryLimit, today: Date, _ calendar: Calendar) -> Streak? {
        let edge = limit.days.map { calendar.day($0 - 1, before: today) }
        var days: [Date] = []
        var dayEnd = Date.distantPast
        for tally in tallies where tally.date >= dayEnd {
            let day = calendar.dayStart(tally.date)
            dayEnd = calendar.nextDay(day)
            if day <= today, day >= edge ?? .distantPast { days.append(day) }
        }
        guard let first = days.first else { return nil }
        var runs: [(start: Date, end: Date, length: Int)] = []
        for day in days {
            if let last = runs.last, calendar.nextDay(last.end) == day {
                runs[runs.count - 1] = (last.start, day, last.length + 1)
            } else {
                runs.append((day, day, 1))
            }
        }
        let best = runs.max { $0.length < $1.length }?.length ?? 0
        let last = runs[runs.count - 1]
        let isAlive = last.end == today || calendar.nextDay(last.end) == today
        return Streak(
            current: limit == .off ? nil : isAlive ? last.length : 0, currentMayBeLonger: limit != .off && isAlive && last.start == edge,
            includesToday: last.end == today, best: best, bestMayBeLonger: runs.contains { $0.length == best && $0.start == edge },
            since: edge ?? first
        )
    }
}

extension Calendar {
    fileprivate func dayStart(_ date: Date) -> Date { startOfDay(for: date) }

    fileprivate func nextDay(_ day: Date) -> Date {
        dateInterval(of: .day, for: day)?.end ?? startOfDay(for: day + 93_600)
    }

    fileprivate func day(_ count: Int, before day: Date) -> Date {
        (0..<count).reduce(day) { day, _ in startOfDay(for: day - 1) }
    }
}
