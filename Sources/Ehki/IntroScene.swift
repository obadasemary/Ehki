import EhkiCore
import SwiftUI

enum IntroScene: Int, CaseIterable, Identifiable {
    case cursor
    case languages
    case keys
    case privacy

    var id: Int { rawValue }
    var next: IntroScene? { IntroScene(rawValue: rawValue + 1) }
    var previous: IntroScene? { IntroScene(rawValue: rawValue - 1) }

    var length: Double {
        switch self {
        case .cursor: 17.6
        case .languages: 13.5
        case .keys: 14.5
        case .privacy: 15.5
        }
    }

    var still: Double {
        switch self {
        case .cursor: 15.1
        case .languages: 12.2
        case .keys: 12.8
        case .privacy: 14.4
        }
    }

    var playTime: Double { length + still }

    private var starts: [Double] {
        switch self {
        case .cursor, .languages: []
        case .keys: [1.4, 2.5, 5.6]
        case .privacy: [0.4, 7, 10.8]
        }
    }

    func step(at time: Double) -> Int? {
        let time = time.truncatingRemainder(dividingBy: length)
        return starts.lastIndex { $0 <= time }
    }
}

struct IntroCue {
    let movement: QandeelMovement
    let start: Double
    var rate = 1.0
    var isMirrored = false
    var until = Double.infinity

    func pose(at time: Double) -> QandeelPose? {
        let moment = (time - start) / rate
        guard moment > 0, moment < min(until, movement.length) else { return nil }
        let pose = movement.pose(at: moment)
        return isMirrored ? pose.mirrored : pose
    }

    func moment(_ time: Double) -> Double { start + time * rate }
}

struct IntroTexts {
    var find: (String) -> String = { Bundle.main.localizedString(forKey: $0, value: $0, table: "Intro") }

    func title(_ scene: IntroScene, style: HoldKey.Style) -> String {
        switch scene {
        case .cursor: find("Speak your way. It gets written.")
        case .languages: find("Two languages, one sentence.")
        case .keys:
            switch style {
            case .hold: find("Hold, speak, let go.")
            case .press: find("Press, speak, press again.")
            case .doublePress: find("Press twice, speak, press once.")
            }
        case .privacy: find("Your voice never leaves home.")
        }
    }

    func detail(_ scene: IntroScene) -> String {
        switch scene {
        case .cursor: find("Ehki writes it where your cursor is.")
        case .languages: find("Mix Arabic and English as you always do. Ehki understands both.")
        case .keys: find("You can choose other keys in Settings.")
        case .privacy:
            find("The network is used for downloads and updates and, only if you connect an account, to send it text, never sound, for translation or meeting summaries.")
        }
    }

    func steps(_ scene: IntroScene, style: HoldKey.Style, keys: String) -> [String] {
        switch scene {
        case .cursor, .languages: []
        case .keys:
            switch style {
            case .hold:
                [filled("Hold %@ in any app", keys), find("Speak, and take your time"), find("Let go, and it is written")]
            case .press:
                [filled("Press %@ in any app", keys), find("Speak, and take your time"), find("Press again, and it is written")]
            case .doublePress:
                [filled("Press %@ twice in any app", keys), find("Speak, and take your time"), find("Press once, and it is written")]
            }
        case .privacy:
            [
                find("Your voice becomes text here, on this Mac"), find("When you dictate, the sound is never saved to a file"),
                find("History is encrypted, with no sound in it. You can turn it off"),
            ]
        }
    }

    func picture(_ scene: IntroScene, story: String) -> String {
        switch scene {
        case .cursor: filled("A jellyfish made of threads hears a voice, and its threads become words at the cursor: %@", story)
        case .languages: filled("The jellyfish hears Arabic on one side and English on the other, and writes both in one sentence: %@", story)
        case .keys: filled("The jellyfish presses the key you chose, listens, then writes the words into a message: %@", story)
        case .privacy: filled("The jellyfish writes inside a Mac. The sound disappears, and a lock closes on the words: %@", story)
        }
    }

    private func filled(_ key: String, _ value: String) -> String { find(key).replacing("%@", with: value) }
}

enum IntroStory {
    static let mixed = "ابعتلي الـ file قبل ما أنزل."

    static func text(_ scene: IntroScene, isArabic: Bool) -> String {
        switch scene {
        case .cursor: isArabic ? "أنا جاي في الطريق." : "I’m on my way."
        case .languages: mixed
        case .keys: isArabic ? "هكلمك بعد الاجتماع." : "I’ll call you later."
        case .privacy: isArabic ? "سرّك في بير." : "Just between us."
        }
    }
}

struct IntroKeys: Equatable {
    let title: String
    let style: HoldKey.Style

    init(_ keys: [SpeakingKeys]) {
        let style = keys.first?.style ?? .hold
        self.style = style
        title = SpeakingKeys.title(of: keys.isEmpty ? SpeakingKeys.standard : keys.filter { $0.style == style })
    }
}
