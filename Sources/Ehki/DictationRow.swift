import EhkiCore
import EhkiLibrary
import SwiftUI

struct DictationRow<Extra: View>: View {
    let dictation: Dictation
    var showsListener = false
    @ViewBuilder let extra: Extra

    var body: some View {
        HStack(spacing: 12) {
            FiveBars(text: dictation.text)
            VStack(alignment: .leading, spacing: 2) {
                Spoken(dictation.text).font(.system(size: 14.5)).fixedSize(horizontal: false, vertical: true)
                details.font(.system(size: 12)).foregroundStyle(Palette.dim).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            extra
        }
    }

    private var details: Text {
        let time = Text(dictation.date, format: .dateTime.hour().minute())
        let app = dictation.appName.map { Text(verbatim: TextDirection.isolated($0)) + Text(verbatim: " · ") } ?? Text(verbatim: "")
        return app + time + (showsListener ? Text(verbatim: " · \(dictation.listener.name)") : Text(verbatim: ""))
    }
}

extension Listener {
    var name: String {
        switch self {
        case .tinyASR: "TinyASR"
        case .qwenCleo: "QwenCleo"
        case .cohere: "Cohere 2B"
        }
    }

    var spaceNeeded: String {
        (package?.bytes ?? 0).spaceNeeded
    }
}

extension Int64 {
    var spaceNeeded: String {
        ((Double(self) + 1_000_000_000) / 1_000_000_000).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en")))
    }
}
