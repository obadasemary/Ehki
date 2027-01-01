import EhkiLibrary
import Observation
import SwiftUI

enum Page: CaseIterable {
    case home
    case history
    case numbers
    case words
    case settings

    static let top: [Page] = [.home, .history, .numbers, .words]
    static let bottom: [Page] = [.settings]

    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .history: "History"
        case .numbers: "Numbers"
        case .words: "Words"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .history: "clock"
        case .numbers: "chart.bar"
        case .words: "character.book.closed"
        case .settings: "slider.horizontal.3"
        }
    }
}

@MainActor
@Observable
final class Navigation {
    private(set) var page = Page.home
    private(set) var fixing: Dictation?
    var wantsListeners = false
    var wantsTranslation = false
    var period = Numbers.Period.sevenDays

    func go(to page: Page) {
        self.page = page
        fixing = nil
    }

    func fix(_ dictation: Dictation) {
        page = .history
        fixing = dictation
    }

    func finishFixing() {
        fixing = nil
    }
}
