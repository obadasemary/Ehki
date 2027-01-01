import Foundation

public struct Preparation: Codable, Equatable, Sendable {
    public var date: Date
    public var microphone: Bool
    public var heard: Bool
    public var probe: Bool?
    public var answered: Double?
    public var noticed: Double?

    public init(date: Date = Date(), microphone: Bool, heard: Bool, probe: Bool? = nil, answered: Double? = nil, noticed: Double? = nil) {
        self.date = date
        self.microphone = microphone
        self.heard = heard
        self.probe = probe
        self.answered = answered
        self.noticed = noticed
    }
}

public struct Numbers: Codable, Equatable, Sendable {
    public var results: [Outcome] = []
    public var preparations: [Preparation] = []
    public init() {}
}

public enum Verdict: String, Sendable {
    case pass = "ينفع"
    case fail = "ماينفعش"
    case open = "لسه"
    case note = "رقم بس"
}

public struct Row: Equatable, Sendable, Identifiable {
    public var question: String
    public var verdict: Verdict
    public var detail: String
    public var id: String { question }
}

public struct Report: Equatable, Sendable {
    public static let words = Words.sentences.reduce(0) { $0 + Words.split($1).count }
    public private(set) var rows: [Row] = []

    public init(_ numbers: Numbers) {
        let results = numbers.results
        microphone(results)
        others(results, numbers.preparations)
        echo(results)
        entire(results)
    }

    public var verdict: Verdict {
        let judged = rows.filter { $0.verdict != .note }
        if judged.contains(where: { $0.verdict == .fail }) { return .fail }
        return !judged.isEmpty && judged.allSatisfy { $0.verdict == .pass } ? .pass : .open
    }

    public var headline: String {
        let echo = rows.contains { $0.verdict == .note && $0.question.hasPrefix("صدى") }
        return verdict.rawValue + (verdict == .pass && echo ? "، بس الصدى محتاج تنضيف ولسه ماتحكمش عليه" : "")
    }

    public var markdown: String {
        let lines = rows.map { "| \($0.question) | \($0.verdict.rawValue) | \($0.detail) |" }
        return (["# نتيجة تجربة التسجيل", "", "**النتيجة:** \(headline)", "", "| السؤال | النتيجة | الأرقام |", "| --- | --- | --- |"]
            + lines + ["", "الأرقام دي مفيهاش صوت ولا كلام من المكالمة."]).joined(separator: "\n") + "\n"
    }

    private mutating func add(_ question: String, _ verdict: Verdict, _ detail: String) {
        rows.append(Row(question: question, verdict: verdict, detail: detail))
    }

    private mutating func microphone(_ results: [Outcome]) {
        let complete = { (take: Take) in take.sentences == Words.sentences.count }
        let quiet = results.filter { $0.mode == .quiet }.flatMap(\.takes).filter(complete)
        for app in CallApp.allCases {
            let takes = results.filter { $0.mode == .call && $0.app == app }.flatMap(\.takes)
            guard app != .other || !takes.isEmpty else { continue }
            for headphones in [false, true] {
                let question = "صوتك في \(app.name)، \(headphones ? "بسماعة" : "من غير سماعة")"
                guard let take = takes.last(where: { $0.headphones == headphones && complete($0) }) else {
                    if app != .other { add(question, .open, "لسه ماقريتش الجمل كلها هنا.") }
                    continue
                }
                let same = quiet.filter { $0.microphone?.id == take.microphone?.id }
                guard let base = same.last(where: { $0.headphones == headphones }) ?? same.last else {
                    add(question, .open, "مفيش قراءة من غير مكالمة بنفس الميكروفون عشان نقارن.")
                    continue
                }
                let level = "مستوى صوتك \(whole(take.speech)) dB، ومن غير مكالمة \(whole(base.speech)) dB. اترفع \(whole(take.gain)) dB."
                guard let hits = take.hits, let wanted = base.hits else {
                    add(question, .open, "\(level) الكلمات ماتحسبتش.")
                    continue
                }
                guard wanted * 2 >= Self.words else {
                    add(question, .open, "\(level) القراءة من غير مكالمة نفسها ماتفهمتش كويس: \(wanted) من \(Self.words) كلمة.")
                    continue
                }
                let share = Double(hits) / Double(wanted)
                guard take.held else {
                    let holders = take.holders.isEmpty ? "محدش" : take.holders.joined(separator: "، ")
                    add(question, .open,
                        "\(level) الكلمات الصح \(hits)، ومن غير مكالمة \(wanted). ماقدرتش أتأكد إن البرنامج كان ماسك الميكروفون. اللي مسكه: \(holders).")
                    continue
                }
                add(question, share >= 0.9 ? .pass : .fail,
                    "\(level) الكلمات الصح \(hits)، ومن غير مكالمة \(wanted)، يعني \(percent(share)). المطلوب 90%.")
            }
        }
        let repeated = Dictionary(grouping: quiet) { $0.microphone?.id ?? "" }.values.first { $0.count > 1 }
        if let first = repeated?.dropLast().last?.hits, let second = repeated?.last?.hits {
            add("الفرق الطبيعي بين قراءتين من غير مكالمة", .note, "\(first) و \(second) كلمة صح من \(Self.words).")
        }
        let channels = Set(results.flatMap(\.channels)).sorted()
        if !channels.isEmpty {
            add("قنوات الميكروفون", .note, "\(channels.map(String.init).joined(separator: " و ")). لو زادت وقت المكالمة يبقى macOS غيّر الميكروفون.")
        }
    }

    private mutating func others(_ results: [Outcome], _ preparations: [Preparation]) {
        for app in CallApp.allCases {
            let calls = results.filter { $0.mode == .call && $0.app == app }
            guard app != .other || !calls.isEmpty else { continue }
            let playing = calls.reduce(0) { $0 + $1.playingSeconds }
            let heard = calls.reduce(0) { $0 + $1.heardSeconds }
            add("صوت الطرف التاني في \(app.name)", heard >= 20 ? .pass : playing >= 60 ? .fail : .open,
                "اتسمع صوت \(whole(heard)) ثانية، والبرنامج كان مشغل صوت \(whole(playing)) ثانية.")
        }
        if let last = preparations.last {
            add("إذن صوت الماك", last.heard ? .pass : .open, last.heard ? "الصوت التجريبي اتسمع." : "الصوت التجريبي ماتسمعش.")
        } else {
            add("إذن صوت الماك", .open, "لسه ماتجربش.")
        }
        if let last = preparations.last(where: { $0.probe != nil }), let probe = last.probe {
            add("فحص الإذن من غير صوت", .note,
                "\(probe ? "قال مسموح" : "قال مرفوض")، والصوت التجريبي \(last.heard ? "اتسمع" : "ماتسمعش"). \(probe == last.heard ? "متفقين." : "مش متفقين.")")
        }
        let refused = preparations.last { !$0.heard && $0.noticed != nil }?.noticed
        add("لو الإذن مرفوض بنعرف؟", refused.map { $0 <= 60 ? .pass : .fail } ?? .open,
            refused.map { "اتعرف بعد \(whole($0)) ثانية." } ?? "لسه ماتجربش والإذن مقفول.")
    }

    private mutating func echo(_ results: [Outcome]) {
        for headphones in [false, true] {
            let question = headphones ? "صدى بالسماعة" : "صدى من غير سماعة"
            let all = results.compactMap { headphones ? $0.echoHeadphones : $0.echoSpeakers }
            let windows = all.reduce(0) { $0 + $1.windows }
            guard windows >= 5, let worst = all.max(by: { $0.share < $1.share }) else {
                add(question, .open, "مفيش كلام كفاية من الطرف التاني عشان نقيس.")
                continue
            }
            let share = Double(all.reduce(0) { $0 + $1.echoing }) / Double(windows)
            var detail = "صوتهم ظاهر في ميكروفونك في \(percent(share)) من الوقت اللي اتكلموا فيه."
            if let level = worst.level { detail += " مستواه \(whole(level)) dB، متأخر \(whole(worst.lag * 1000)) مللي ثانية." }
            if share > 0.05 { detail += " ده قبل أي تنضيف، والحكم بعد التنضيف مش من شغل الأداة دي." }
            add(question, share <= 0.05 ? .pass : .note, detail)
        }
    }

    private mutating func entire(_ results: [Outcome]) {
        if let long = results.last(where: { $0.mode == .long }) {
            let good = long.deadBlocks == 0 && long.heardSeconds >= long.playingSeconds * 0.2 && intact(long)
            add("الساعة الكاملة", !good ? .fail : long.seconds >= 3_540 && long.playingSeconds >= 3_000 ? .pass : .open,
                "اتسجل \(whole(long.seconds / 60)) دقيقة، وكان فيه صوت شغال \(whole(long.playingSeconds / 60)) دقيقة. أجزاء ميتة: \(long.deadBlocks).")
        } else {
            add("الساعة الكاملة", .open, "لسه ماتجربتش.")
        }
        guard !results.isEmpty else {
            add("تقطيع في التسجيل", .open, "مفيش تسجيل لسه.")
            add("تغيير السماعة أو الميكروفون", .open, "مفيش تسجيل لسه.")
            return
        }
        let mine = results.map(\.myLongestLoss).max() ?? 0
        let theirs = results.map(\.othersLongestLoss).max() ?? 0
        let silence = results.map(\.mySilence).max() ?? 0
        add("تقطيع في التسجيل", results.allSatisfy { intact($0) } ? .pass : .fail,
            "أطول قطع عندك \(tenth(mine)) ثانية، وعندهم \(tenth(theirs)) ثانية. أطول صمت تام في ميكروفونك \(tenth(silence)) ثانية.")
        let changes = results.flatMap(\.changes).filter(\.isDevice)
        if changes.isEmpty {
            add("تغيير السماعة أو الميكروفون", .open, "ماحصلش تغيير. وصّل السماعة أو شيلها وإنت بتسجل.")
        } else {
            let slowest = changes.compactMap(\.seconds).max() ?? 0
            let broken = changes.count { $0.seconds == nil }
            add("تغيير السماعة أو الميكروفون", broken == 0 && slowest <= 5 ? .pass : .fail,
                "حصل \(changes.count) مرة. أطول رجوع \(tenth(slowest)) ثانية. ماترجعش: \(broken).")
        }
        let drifts = results.flatMap { [$0.myDrift, $0.othersDrift].compactMap { $0 } }.map(abs)
        if let most = drifts.max() {
            add("فرق الساعة بين الجهازين", .note, "أكبر فرق اتصلح \(whole(most)) جزء في المليون.")
        }
    }

    private func intact(_ result: Outcome) -> Bool {
        result.finished && result.myLongestLoss <= 1 && result.othersLongestLoss <= 1 && result.mySilence < 2
            && result.myLoss + result.othersLoss <= max(1, result.seconds * 0.001)
    }

    private func whole(_ value: some BinaryFloatingPoint) -> String { String(Int(Double(value).rounded())) }
    private func tenth(_ value: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value) }
    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded(.down)))%" }
}
