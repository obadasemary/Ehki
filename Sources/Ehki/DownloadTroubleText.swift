import EhkiCore
import SwiftUI

extension DownloadTrouble {
    func text(_ name: String, space: String) -> Text {
        switch self {
        case .noSpace: Text("Not enough free space. \(name) needs about \(space) GB.")
        case .damaged: Text("The downloaded file was damaged and was removed. Try again.")
        case .stopped: Text("The download stopped. Try again and it continues from where it was.")
        case .notRemoved: Text("\(name) could not be removed. Try again.")
        }
    }
}
