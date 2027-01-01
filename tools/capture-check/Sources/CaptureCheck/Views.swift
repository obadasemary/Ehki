import AppKit
import CaptureKit
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case prepare = "1. التجهيز"
    case long = "2. ساعة من تسجيل عام"
    case quiet = "3. قراءة من غير مكالمة"
    case call = "4. المكالمة"
    case report = "5. النتيجة والمسح"
    var id: String { rawValue }
}

struct CheckView: View {
    let model: CheckModel
    @State var page = Page.prepare
    @State var agreed = false
    @State var app = CallApp.zoom
    @State private var confirming = false

    static let consent = "هسجل المكالمة دي على جهازي حوالي 15 دقيقة عشان أجرب برنامج. التسجيل مش هيخرج من الجهاز وهيتمسح بعد التجربة على طول. عندك مانع؟"

    var body: some View {
        VStack(spacing: 0) {
            if model.phase == .recording { RecordingBar(model: model) }
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Page.allCases) { item in
                        Button { page = item } label: {
                            Text(item.rawValue).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                                .background(page == item ? Color.accentColor.opacity(0.2) : .clear, in: .rect(cornerRadius: 6))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.busy)
                    }
                    Spacer()
                    Text("مسجل دلوقتي: \(model.stored.files) ملف").font(.caption).foregroundStyle(.secondary)
                }
                .padding(12)
                .frame(width: 210)
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        content
                        if model.phase == .finishing || model.phase == .preparing { ProgressView().controlSize(.small) }
                        if model.judgesWords == false {
                            Label("الموديل TinyASR مش شغال هنا، فالكلمات مش هتتحسب. ماتعملش المكالمة قبل ما يتصلح.", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
                        if let message = model.message { Label(message, systemImage: "info.circle") }
                        if let problem = model.problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                        if model.needsRestart { Button("اقفل البرنامج") { NSApp.terminate(nil) } }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
            }
        }
        .frame(minWidth: 780, minHeight: 600)
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.locale, Locale(identifier: "ar_EG@numbers=latn"))
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .prepare: prepare
        case .quiet: quiet
        case .call: call
        case .long: long
        case .report: results
        }
    }

    private func steps(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title2.bold())
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline) {
                    Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var prepare: some View {
        VStack(alignment: .leading, spacing: 16) {
            steps("التجهيز", [
                "دوس \"جرّب الصوت\". macOS هيسألك عن الميكروفون وبعدين عن صوت الماك. رد على كل سؤال على طول.",
                "هتسمع نغمة قصيرة. البرنامج بيتأكد إنه سامعها وسامع الميكروفون. مفيش حاجة بتتحفظ هنا.",
                "لما تطلع \"تمام\"، روح للخطوة 2.",
                "في الآخر: اقفل إذن صوت الماك من الإعدادات وافتح البرنامج ودوس هنا تاني، عشان نعرف إنه بيلاحظ الرفض. وبعدها افتح الإذن تاني ودوس هنا كمان مرة.",
            ])
            HStack {
                Button("جرّب الصوت") { Task { await model.prepare() } }.buttonStyle(.borderedProminent).disabled(model.busy || model.needsRestart)
                Button("افتح إعدادات الإذن") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                }
            }
        }
    }

    private var quiet: some View {
        VStack(alignment: .leading, spacing: 16) {
            steps("قراءة من غير مكالمة", [
                "اقفل أي مكالمة وأي صوت شغال. اقعد في نفس المكان اللي هتتكلم منه في المكالمة.",
                "دوس \"ابدأ التسجيل\"، وبعدها \"ابدأ القراءة\".",
                "اقرا كل جملة بصوتك العادي، وبعدها دوس \"التالي\" أو مفتاح المسافة. لو غلطت دوس \"عيد الجملة\".",
                "لو هتستخدم ميكروفون السماعة في المكالمة، وصّلها واقرا مرة تانية. المقارنة لازم تبقى بنفس الميكروفون.",
                "بعد 10 جمل دوس \"وقّف\".",
            ])
            recordButton { model.start(.quiet) }
            ReadingView(model: model)
        }
    }

    private var call: some View {
        VStack(alignment: .leading, spacing: 16) {
            steps("المكالمة", [
                "قول للطرف التاني الأول إنك هتسجل، واستنى موافقته. ممكن تبعتله الرسالة اللي تحت. أو استخدم جهازك التاني.",
                "اختار البرنامج، وادخل المكالمة والمايك مفتوح، وبعدين دوس \"ابدأ التسجيل\".",
                "من غير سماعة: اطلب منه يسكت، واقرا الـ 10 جمل. بعدها خليه يتكلم دقيقة وإنت ساكت.",
                "وصّل السماعة والتسجيل شغال. اتأكد إن الشريط الأحمر كاتب \"سماعة ودن\"، ولو لأ دوس عليها. اقرا الجمل تاني، وخليه يتكلم دقيقة كمان.",
                "دوس \"وقّف\". اعمل نفس الكلام في البرنامج التاني. حوالي 7 دقايق لكل برنامج.",
            ])
            Text("كتم المايك في المكالمة مش بيوقف التسجيل هنا.").foregroundStyle(.secondary)
            HStack(alignment: .top) {
                Text(Self.consent).padding(10).background(.quaternary, in: .rect(cornerRadius: 8))
                Button("انسخ") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.consent, forType: .string)
                }
            }
            Picker("البرنامج", selection: $app) { ForEach(CallApp.allCases, id: \.self) { Text($0.name) } }
                .pickerStyle(.segmented).frame(width: 340).disabled(model.busy)
            Toggle("قلت للطرف التاني ووافق، أو ده جهازي التاني", isOn: $agreed).disabled(model.busy)
            recordButton(enabled: agreed) { model.start(.call, app: app) }
            ReadingView(model: model)
        }
    }

    private var long: some View {
        VStack(alignment: .leading, spacing: 16) {
            steps("ساعة من تسجيل عام", [
                "شغّل أي بودكاست عام طويل في المتصفح، من غير مكالمة، وعلى سماعات الماك مش سماعة ودن.",
                "دوس \"ابدأ التسجيل\". الميكروفون هيسجل الأوضة كمان، فماتتكلمش في حاجة خاصة.",
                "سيب الماك مفتوح ومتوصل بالكهربا. ماتقفلش الغطا.",
                "لما الوقت يعدي ساعة، دوس \"وقّف\". البرنامج مش بيقف لوحده.",
            ])
            recordButton { model.start(.long) }
            if model.phase == .recording, model.live.seconds >= 3_600 {
                Label("الساعة كملت. دوس وقّف.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }

    private func recordButton(enabled: Bool = true, _ start: @escaping () -> Void) -> some View {
        VStack(alignment: .leading) {
            Button("ابدأ التسجيل", action: start).buttonStyle(.borderedProminent).tint(.red)
                .disabled(model.busy || !model.ready || model.needsRestart || !enabled)
            if !model.ready { Text("لازم التجهيز ينجح الأول.").font(.callout).foregroundStyle(.secondary) }
        }
    }

    private var results: some View {
        let report = model.report
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("النتيجة: \(report.headline)").font(.title2.bold())
                Spacer()
                Button("انسخ التقرير") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report.markdown, forType: .string)
                }
            }
            if !model.busy, !model.unfinished.isEmpty {
                Button("احسب تسجيل ماتحسبش (\(model.unfinished.count))") { Task { await model.finishUnfinished() } }
            }
            ForEach(report.rows) { row in
                HStack(alignment: .top) {
                    Text(row.verdict.rawValue).bold().foregroundStyle(color(row.verdict)).frame(width: 64, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.question).bold()
                        Text(row.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Divider()
            }
            HStack {
                Button("امسح كل التسجيلات", role: .destructive) { confirming = true }.buttonStyle(.borderedProminent).tint(.red)
                Button("ابدأ الأرقام من الأول") { model.forgetNumbers() }
            }
            .disabled(model.busy)
            Text("المسح بيشيل كل الصوت من غير سلة المهملات. التقرير بيفضل، وهو أرقام بس.").font(.callout).foregroundStyle(.secondary)
        }
        .confirmationDialog("تمسح كل اللي اتسجل؟", isPresented: $confirming) {
            Button("امسح", role: .destructive) { model.deleteEverything() }
            Button("لأ", role: .cancel) {}
        } message: { Text("مفيش رجوع بعدها.") }
    }

    private func color(_ verdict: Verdict) -> Color {
        switch verdict {
        case .pass: .green
        case .fail: .red
        case .open: .orange
        case .note: .secondary
        }
    }
}

struct RecordingBar: View {
    let model: CheckModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                Label("بيسجل", systemImage: "record.circle.fill").font(.title3.bold())
                Text(time).font(.title3.monospacedDigit())
                Meter(name: "إنت", level: model.live.me, color: .orange)
                Meter(name: "هم", level: model.live.others, color: .cyan)
                Spacer()
                if let route = model.route {
                    Button(route.headphones ? "سماعة ودن" : "سماعات الماك") { model.switchHeadphones() }
                        .help("لو غلط، دوس عشان تغيرها").foregroundStyle(.white)
                }
                Button("وقّف") { Task { await model.stop() } }.controlSize(.large).buttonStyle(.borderedProminent).tint(.black)
            }
            if model.live.cannotHear {
                Label("مش سامع الباقيين. فيه برنامج مشغل صوت ومفيش حاجة واصلة.", systemImage: "ear.trianglebadge.exclamationmark").bold()
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .background(Color(red: 0.7, green: 0.08, blue: 0.1))
    }

    private var time: String {
        let seconds = Int(model.live.seconds)
        return String(format: "%d:%02d:%02d", locale: Locale(identifier: "en_US_POSIX"), seconds / 3_600, seconds / 60 % 60, seconds % 60)
    }
}

struct Meter: View {
    let name: String
    let level: Float
    let color: Color

    var body: some View {
        HStack {
            Text(name).fixedSize()
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.35))
                Capsule().fill(color).frame(width: 120 * CGFloat(min(1, max(0, (level + 80) / 80))))
            }
            .frame(width: 120, height: 8)
            Text("\(Int(level)) dB").font(.caption.monospacedDigit()).frame(width: 56, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ReadingView: View {
    let model: CheckModel

    var body: some View {
        if model.phase == .recording {
            VStack(alignment: .leading, spacing: 14) {
                if let reading = model.reading, !reading.done {
                    Text("جملة \(reading.index + 1) من \(Words.sentences.count)").foregroundStyle(.secondary)
                    Text(Words.sentences[reading.index]).font(.title).fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("التالي") { model.nextSentence() }.keyboardShortcut(.space, modifiers: []).buttonStyle(.borderedProminent)
                        Button("عيد الجملة") { model.repeatSentence() }
                    }
                } else {
                    if model.completed > 0 { Label("خلصت قراءة \(model.completed).", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                    Button(model.completed == 0 ? "ابدأ القراءة" : "اقرا الجمل تاني") { model.beginReading() }.buttonStyle(.borderedProminent)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        }
    }
}
