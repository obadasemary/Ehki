import EhkiLibrary
import Observation
import SwiftUI

enum Page: CaseIterable {
    case home
    case history
    case words
    case settings

    static let top: [Page] = [.home, .history, .words]
    static let bottom: [Page] = [.settings]

    var title: LocalizedStringKey {
        switch self {
        case .home: "Home"
        case .history: "History"
        case .words: "Words"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .history: "clock"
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
