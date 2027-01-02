import Foundation

public struct DayTotal: Codable, Equatable, Sendable {
    public var dictations = 0
    public var words = 0
    public var arabicLetters = 0
    public var englishLetters = 0
    public var measured = 0
    public var spokenWords = 0
    public var speaking = 0.0
    public var waiting = 0.0

    public init() {}

    public init(_ tallies: [Tally]) {
        for tally in tallies { add(tally) }
    }

    public mutating func add(_ tally: Tally) { change(by: tally, 1) }

    public mutating func subtract(_ tally: Tally) { change(by: tally, -1) }

    private mutating func change(by tally: Tally, _ sign: Int) {
        func changed(_ value: Int, _ amount: Int) -> Int { max(0, value + sign * amount) }
        dictations = changed(dictations, tally.dictations)
        words = changed(words, tally.words)
        arabicLetters = changed(arabicLetters, tally.arabicLetters)
        englishLetters = changed(englishLetters, tally.englishLetters)
        guard let spoke = tally.speakingTime, let waited = tally.waitingTime else { return }
        measured = changed(measured, tally.measuredDictations)
        spokenWords = changed(spokenWords, tally.spokenWords)
        speaking = measured == 0 ? 0 : max(0, speaking + Double(sign) * spoke)
        waiting = measured == 0 ? 0 : max(0, waiting + Double(sign) * waited)
    }
}

public enum DayName {
    public static func of(_ date: Date, in zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func start(of name: String, in zone: TimeZone) -> Date? {
        let parts = name.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let noon = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
        return calendar.date(from: noon).map(calendar.startOfDay)
    }
}

public struct SharedTotals: Equatable, Sendable {
    public let device: String
    public let zone: TimeZone
    public let days: [Origin: DayTotal]

    public init(device: String, zone: TimeZone, days: [Origin: DayTotal]) {
        self.device = device
        self.zone = zone
        self.days = days
    }

    public var hasOtherDevices: Bool { days.keys.contains { $0.device != device } }

    public func origin(of tally: Tally) -> Origin {
        tally.origin ?? Origin(device: device, day: DayName.of(tally.date, in: zone))
    }

    public func joined(with tallies: [Tally], onlyHere: Bool = false, now: TimeZone = .current) -> [Tally] {
        let tallies = onlyHere ? tallies.filter { origin(of: $0).device == device } : tallies
        var rest = onlyHere ? days.filter { $0.key.device == device } : days
        for tally in tallies { rest[origin(of: tally)]?.subtract(tally) }
        return tallies + rest.compactMap { origin, total in
            guard total.dictations > 0, let date = DayName.start(of: origin.day, in: now) else { return nil }
            return Tally(total, on: date, origin: origin)
        }
    }
}
