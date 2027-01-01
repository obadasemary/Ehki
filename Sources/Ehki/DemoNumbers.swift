#if DEBUG
import AppKit
import EhkiCore
import EhkiLibrary
import SwiftUI

extension Demo {
    private static let apps = [
        ("Notes", "demo.notes"), ("Mail", "demo.mail"), ("Notes", "demo.notes"), ("رسائل", "demo.messages"), ("Safari", "demo.safari"),
        ("Mail", "demo.mail"), ("Notes", "demo.notes"), ("Pages", "demo.pages"), ("رسائل", "demo.messages"), ("Xcode", "demo.xcode"),
        ("Calendar", "demo.calendar"),
    ]
    private static let sentences = [
        "محتاجين نراجع الكلام اللي في أول شاشة قبل ما نسلمها، وبعدها نبعت النسخة للفريق.",
        "Thanks, I will look at it tomorrow morning and send you my notes before lunch.",
        "ابعتلي الـ screenshot بتاع صفحة الدفع لو سمحت.",
        "عندنا اجتماع الساعة خمسة ونص، وعايزين نخلص الـ review قبله لو ينفع.",
    ]

    static func invented(days: Int, perDay: Int, skipping gaps: Set<Int> = [], measuredFor measured: Int = .max) -> [Dictation] {
        let today = Calendar.current.startOfDay(for: .now)
        return (0..<days).filter { !gaps.contains($0) }.flatMap { back -> [Dictation] in
            let day = Calendar.current.date(byAdding: .day, value: -back, to: today)!
            return (0..<(perDay + back * 7 % 4)).map { index in
                let number = back * 13 + index * 5
                let text = sentences[number % sentences.count]
                let words = Double(TextRules.wordCount(text))
                return Dictation(
                    date: day + Double(index * 5_400 + number % 50 * 60) + (back == 0 ? 0 : 32_400), text: text, heard: text,
                    appName: apps[number % apps.count].0, appBundleID: apps[number % apps.count].1, listener: .tinyASR,
                    speakingTime: back < measured ? words * 0.46 : nil, waitingTime: back < measured ? 0.9 : nil
                )
            }
        }
    }

    private static func counting(_ items: [Dictation], _ period: Numbers.Period, limit: HistoryLimit = .forever) -> AppModel {
        let place = place { MemoryLibrary(items) }
        place.defaults.set(limit.rawValue, forKey: "historyLimit")
        let model = AppModel(place: place)
        model.settings.finishedSetup = true
        model.navigation.go(to: .numbers)
        model.navigation.period = period
        return model
    }

    static func shootNumbers(into folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let many = invented(days: 75, perDay: 4, skipping: [5, 6, 20, 41], measuredFor: 19)
        let old = many.map { Dictation(date: $0.date, text: $0.text, heard: $0.heard, appName: $0.appName, appBundleID: nil, listener: .tinyASR) }
        let cases: [(String, [Dictation], Numbers.Period, HistoryLimit, Double, Double)] = [
            ("many-7", many, .sevenDays, .forever, 860, 1_240), ("many-30", many, .thirtyDays, .forever, 860, 1_240),
            ("many-all", many, .all, .forever, 860, 1_240), ("many-today", invented(days: 3, perDay: 12), .today, .forever, 860, 1_240),
            ("many-90", many, .ninetyDays, .forever, 860, 1_240), ("many-180", many, .oneEightyDays, .forever, 860, 1_240),
            ("many-year", invented(days: 330, perDay: 2), .year, .forever, 860, 1_240),
            ("many-narrow", many, .thirtyDays, .forever, 480, 1_480), ("few", Array(invented(days: 2, perDay: 2).prefix(3)), .sevenDays, .forever, 860, 760),
            ("empty", [], .sevenDays, .forever, 860, 460), ("off-empty", [], .sevenDays, .off, 860, 460),
            ("off-kept", old, .all, .off, 860, 1_140), ("limit-30", invented(days: 30, perDay: 3), .all, .thirtyDays, 860, 1_240),
            ("nothing-today", many.filter { $0.date < Calendar.current.startOfDay(for: .now) }, .today, .forever, 860, 520),
        ]
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: name)
            let suffix = "\(AppLanguage.code)-\(name == .aqua ? "light" : "dark").png"
            for (title, items, period, limit, width, height) in cases {
                let model = counting(items, period, limit: limit)
                let opensSum = title == "many-7" || title == "many-narrow"
                await save(
                    WindowFrame(navigation: model.navigation) { NumbersPage(model: model, showsSum: opensSum) }, width: width, height: height,
                    to: folder.appending(path: "\(title)-\(suffix)"), prepare: model
                )
            }
            let end = counting(many, .thirtyDays)
            await save(
                WindowFrame(navigation: end.navigation) { NumbersPage(model: end).defaultScrollAnchor(.bottom) }, width: 860, height: 620,
                to: folder.appending(path: "many-30-end-\(suffix)"), prepare: end
            )
            let home = counting(many, .sevenDays)
            home.navigation.go(to: .home)
            await save(MainView(model: home), width: 860, height: 620, to: folder.appending(path: "home-\(suffix)"), prepare: home)
        }
    }
}
#endif
