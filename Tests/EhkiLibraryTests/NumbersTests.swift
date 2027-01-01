import EhkiCore
import Foundation
import Testing
@testable import EhkiLibrary

private func calendar(_ zone: String = "Africa/Cairo", firstWeekday: Int = 7) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    calendar.firstWeekday = firstWeekday
    return calendar
}

private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, in calendar: Calendar = calendar()) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func said(
    _ date: Date, words: Int = 10, app: String? = "Notes", id: String? = nil, speaking: Double? = nil, waiting: Double? = nil, text: String? = nil
) -> Tally {
    Tally(Dictation(
        date: date, text: text ?? Array(repeating: "كلمة", count: words).joined(separator: " "), heard: "", appName: app, appBundleID: id,
        listener: .tinyASR, speakingTime: speaking, waitingTime: waiting
    ))
}

private func numbers(
    _ tallies: [Tally], _ period: Numbers.Period = .all, now: Date, limit: HistoryLimit = .forever, in calendar: Calendar = calendar()
) -> Numbers {
    Numbers(tallies, period: period, limit: limit, now: now, calendar: calendar)
}

struct NumbersTests {
    private let now = at(2026, 12, 31, 15)

    @Test func periodsStartAtMidnightAndIncludeToday() {
        let all = [
            said(at(2026, 12, 31, 0), words: 1), said(at(2026, 12, 30, 23, 59), words: 2), said(at(2026, 12, 25, 0), words: 4),
            said(at(2026, 12, 24, 23, 59), words: 8), said(at(2026, 12, 2, 0), words: 16), said(at(2026, 12, 1, 23, 59), words: 32),
        ]
        #expect(numbers(all, .today, now: now).words == 1)
        #expect(numbers(all, .sevenDays, now: now).words == 7)
        #expect(numbers(all, .thirtyDays, now: now).words == 31)
        #expect(numbers(all, .all, now: now).words == 63)
        #expect(numbers(all, .sevenDays, now: now).dictations == 3)
        #expect(numbers(all, .all, now: now).start == at(2026, 12, 1, 0))
    }

    @Test func nothingIsNotAnError() {
        for period in Numbers.Period.allCases {
            let none = numbers([], period, now: now)
            #expect(none.words == 0 && none.dictations == 0 && none.apps.isEmpty)
            #expect(none.measured == nil && none.streak == nil && none.arabicPercent == nil)
            #expect(none.busiestHour == nil && none.busiestWeekday == nil)
        }
    }

    @Test func theSameMomentBelongsToTheDayOfThePersonsOwnZone() {
        let moment = at(2026, 12, 30, 23, 30)
        #expect(numbers([said(moment)], .today, now: now).dictations == 0)
        let tokyo = calendar("Asia/Tokyo")
        #expect(numbers([said(moment)], .today, now: at(2026, 12, 31, 15, in: tokyo), in: tokyo).dictations == 1)
    }

    @Test(arguments: Numbers.Period.allCases)
    func barsHoldEveryWordExactlyOnce(period: Numbers.Period) {
        for zone in ["Africa/Cairo", "America/New_York", "Australia/Lord_Howe", "UTC"] {
            let calendar = calendar(zone)
            for (month, day) in [(4, 24), (4, 5), (3, 8), (10, 30), (10, 29), (11, 1), (10, 4), (12, 31)] {
                let now = at(2026, month, day, 20, in: calendar)
                let all = (0..<400).map { said(now - Double($0) * 7_300, words: 1 + $0 % 5) }
                let result = numbers(all, period, now: now, in: calendar)
                #expect(result.bars.reduce(0) { $0 + $1.words } == result.words)
                #expect(result.bars.reduce(0) { $0 + $1.dictations } == result.dictations)
                #expect(zip(result.bars, result.bars.dropFirst()).allSatisfy { $0.end == $1.start })
                if period == .sevenDays { #expect(result.bars.count == 7) }
                if period == .thirtyDays { #expect(result.bars.count == 30) }
                if period == .ninetyDays { #expect((13...14).contains(result.bars.count)) }
                if period == .oneEightyDays { #expect((26...27).contains(result.bars.count)) }
                if period == .year { #expect((12...13).contains(result.bars.count)) }
            }
        }
    }

    @Test func aDayWithAClockChangeHasItsRealHours() {
        let spring = numbers([said(at(2026, 4, 24, 5))], .today, now: at(2026, 4, 24, 20))
        #expect(spring.start == at(2026, 4, 24, 1))
        #expect(spring.bars.count == 23)
        let autumn = numbers([said(at(2026, 10, 29, 5))], .today, now: at(2026, 10, 29, 20))
        #expect(autumn.bars.count == 25)
    }

    @Test(arguments: [(4, 27), (11, 2)])
    func aStreakSurvivesAClockChange(month: Int, day: Int) {
        let calendar = calendar()
        let now = at(2026, month, day, 20)
        let all = (0..<8).flatMap { back -> [Tally] in
            let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -back, to: now)!)
            return [said(start), said(calendar.dateInterval(of: .day, for: start)!.end - 1)]
        }.filter { $0.date <= now }
        let streak = numbers(all, now: now).streak
        #expect(streak?.current == 8 && streak?.best == 8)
    }

    @Test func theUnitOfAllTimeGrowsWithTheHistory() {
        func unit(_ days: Int) -> Calendar.Component { numbers([said(now - Double(days) * 86_400)], now: now).barUnit }
        #expect([3, 29, 60, 400, 2_500].map(unit) == [.day, .day, .weekOfYear, .month, .year])
        #expect(numbers([said(now - 2_500 * 86_400), said(now)], now: now).bars.reduce(0) { $0 + $1.dictations } == 2)
    }

    @Test func aRecordFromAWrongClockIsCountedOnceAndNotInTheStreak() {
        let result = numbers([said(now), said(at(2027, 3, 1))], now: now)
        #expect(result.dictations == 2)
        #expect(result.bars.reduce(0) { $0 + $1.dictations } == 2)
        #expect(result.streak?.current == 1 && result.streak?.best == 1)
        #expect(numbers([said(at(2027, 3, 1))], now: now).streak == nil)
    }

    @Test func appsAreJoinedByIdentifierAndKeepTheNewestName() {
        let all = [
            said(now - 300, words: 5, app: "Messages", id: "sms"), said(now - 200, words: 6, app: "رسائل", id: "sms"),
            said(now - 100, words: 7, app: "Mail", id: "mail"), said(now - 50, words: 1, app: nil),
        ]
        #expect(numbers(all, now: now).apps == [
            .init(name: "رسائل", words: 11, dictations: 2), .init(name: "Mail", words: 7, dictations: 1), .init(name: nil, words: 1, dictations: 1),
        ])
    }

    @Test func busiestTimesNeedTenDictations() {
        let few = (0..<9).map { said(at(2026, 12, 29, 10, $0)) }
        #expect(numbers(few, .sevenDays, now: now).busiestHour == nil)
        let many = few + [said(at(2026, 12, 30, 18), words: 5)]
        #expect(numbers(many, .sevenDays, now: now).busiestHour == 10)
        #expect(numbers(many, .sevenDays, now: now).busiestWeekday == 3)
        #expect(numbers(many.map { said($0.date + 2 * 86_400) }.filter { $0.date < now }, .today, now: now).busiestWeekday == nil)
    }

    @Test func lettersAreSplitAndNeverRoundedAway() {
        #expect(TextRules.letterCounts("الـ Merge، خُلص 123 ٤٥") == (arabic: 5, english: 5))
        #expect(TextRules.letterCounts("café") == (arabic: 0, english: 4))
        #expect(numbers([said(now, text: String(repeating: "ا", count: 999) + "b")], now: now).arabicPercent == 99)
        #expect(numbers([said(now, text: String(repeating: "b", count: 999) + "ا")], now: now).arabicPercent == 1)
        #expect(numbers([said(now, text: "ab")], now: now).arabicPercent == 0)
        #expect(numbers([said(now, text: "12 34")], now: now).arabicPercent == nil)
    }
}

struct TimeSavedTests {
    private let now = at(2026, 12, 31, 15)

    @Test func itIsTypingMinusSpeakingAndWaiting() throws {
        let all = [said(now, words: 100, speaking: 40, waiting: 2), said(now - 60, words: 60, speaking: 30, waiting: 3)]
        let measured = try #require(numbers(all, .today, now: now).measured)
        #expect((measured.words, measured.speaking, measured.waiting, measured.dictations) == (160, 70, 5, 2))
        #expect(measured.typing(at: 40) == 240)
        #expect(measured.saved(at: 40) == 165)
        #expect(measured.saved(at: 80) == 45)
        #expect(measured.wordsPerMinute == 137)
    }

    @Test func itIsNeverBelowZero() throws {
        let measured = try #require(numbers([said(now, words: 2, speaking: 40, waiting: 9)], now: now).measured)
        #expect(measured.saved(at: 40) == 0)
        #expect(measured.saved(at: 0) == 71)
    }

    @Test func aSlowDictationIsNotHidden() throws {
        let all = [said(now, words: 40, speaking: 20, waiting: 0), said(now, words: 1, speaking: 20, waiting: 10)]
        #expect(try #require(numbers(all, now: now).measured).saved(at: 40) == 12)
    }

    @Test func onlyDictationsWithBothTimesCount() throws {
        let all = [
            said(at(2026, 12, 1), words: 1_000), said(at(2026, 12, 2), words: 500, speaking: 10), said(at(2026, 12, 3), words: 500, waiting: 10),
            said(at(2026, 12, 20), words: 40, speaking: 20, waiting: 1), said(now, words: 40, speaking: 20, waiting: 1),
        ]
        let whole = numbers(all, now: now)
        #expect(whole.words == 2_080 && whole.dictations == 5)
        #expect(whole.measured?.words == 80 && whole.measured?.dictations == 2)
        #expect(whole.measured?.since == at(2026, 12, 20))
        #expect(numbers(all, .today, now: now).measured?.since == at(2026, 12, 20))
        #expect(numbers(Array(all.prefix(3)), now: now).measured == nil)
    }

    @Test func aSpeedNeedsHalfAMinuteOfSpeech() {
        #expect(numbers([said(now, speaking: 3, waiting: 1)], now: now).measured?.wordsPerMinute == nil)
        #expect(numbers([said(now, words: 60, speaking: 30, waiting: 1)], now: now).measured?.wordsPerMinute == 120)
    }

    @Test(arguments: [Double.nan, .infinity, -1])
    func anImpossibleTimeIsLeftOut(time: Double) {
        #expect(said(now, speaking: time, waiting: 1).speakingTime == nil)
    }
}

struct StreakTests {
    private let now = at(2026, 12, 31, 15)

    private func days(_ back: [Int]) -> [Tally] { back.map { said(at(2026, 12, 31) - Double($0) * 86_400) } }

    @Test func itCountsDaysInARowAndKeepsTheBest() {
        let streak = numbers(days([0, 0, 1, 2, 5, 6, 7, 8, 9]), .today, now: now).streak
        #expect(streak?.current == 3 && streak?.best == 5)
        #expect(streak?.includesToday == true)
    }

    @Test func todayIsNotMissedUntilItEnds() {
        #expect(numbers(days([1, 2]), now: now).streak?.current == 2)
        #expect(numbers(days([1, 2]), now: now).streak?.includesToday == false)
        #expect(numbers(days([2, 3]), now: now).streak?.current == 0)
        #expect(numbers(days([2, 3]), now: now).streak?.best == 2)
    }

    @Test func deletingADayBreaksIt() {
        #expect(numbers(days([0, 1, 2, 3]), now: now).streak?.best == 4)
        #expect(numbers(days([0, 1, 3]), now: now).streak?.best == 2)
        #expect(numbers([], now: now).streak == nil)
    }

    @Test func withThirtyDaysItSaysItMayBeLonger() {
        let long = numbers(days(Array(0...30)), now: now, limit: .thirtyDays).streak
        #expect(long?.current == 30 && long?.currentMayBeLonger == true)
        #expect(long?.best == 30 && long?.bestMayBeLonger == true)
        let short = numbers(days([0, 1, 2, 10]), now: now, limit: .thirtyDays).streak
        #expect(short?.current == 3 && short?.currentMayBeLonger == false && short?.bestMayBeLonger == false)
        #expect(short?.since == at(2026, 12, 2, 0))
        #expect(numbers(days(Array(0...30)), now: now).streak?.current == 31)
    }

    @Test(arguments: [(HistoryLimit.ninetyDays, 90), (.oneEightyDays, 180), (.year, 365)])
    func aLongerLimitWorksLikeThirtyDays(limit: HistoryLimit, kept: Int) {
        let streak = numbers(days(Array(0...kept)), now: now, limit: limit).streak
        #expect(streak?.current == kept && streak?.currentMayBeLonger == true)
        let offered = Numbers.Period.offered(with: limit)
        #expect(offered.last?.days == kept && !offered.contains(.all))
    }

    @Test func longPeriodsCountWholeDays() {
        let all = days(Array(0..<400))
        #expect(numbers(all, .ninetyDays, now: now).dictations == 90)
        #expect(numbers(all, .oneEightyDays, now: now).dictations == 180)
        #expect(numbers(all, .year, now: now).dictations == 365)
    }

    @Test func withHistoryOffThereIsNoCurrentStreak() {
        let streak = numbers(days([0, 1, 2]), now: now, limit: .off).streak
        #expect(streak?.current == nil && streak?.best == 3)
        #expect(Numbers.Period.offered(with: .off).contains(.all))
        #expect(!Numbers.Period.offered(with: .thirtyDays).contains(.all))
    }

    @Test func travelReadsTheSameMomentsInTheNewZone() {
        let all = [said(at(2026, 12, 30, 1)), said(at(2026, 12, 31, 1))]
        #expect(numbers(all, now: now).streak?.best == 2)
        let newYork = calendar("America/New_York")
        let there = numbers(all, now: now, in: newYork).streak
        #expect(there?.best == 2 && there?.includesToday == false)
    }
}
