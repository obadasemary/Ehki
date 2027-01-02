import EhkiCore
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class EdgeMarkChoice {
    private let defaults: UserDefaults

    var isShown: Bool { didSet { defaults.set(isShown, forKey: "showsEdgeMark") } }
    var spot: EdgeSpot { didSet { defaults.set(try? JSONEncoder().encode(spot), forKey: "edgeMarkSpot") } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        isShown = defaults.object(forKey: "showsEdgeMark") as? Bool ?? true
        spot = defaults.data(forKey: "edgeMarkSpot").flatMap { try? JSONDecoder().decode(EdgeSpot.self, from: $0) } ?? EdgeSpot()
    }
}

struct EdgeMarkSetting: View {
    @Bindable var choice: EdgeMarkChoice

    var body: some View {
        Setting(title: "Mark on the edge of the screen", detail: "Shows that Ehki is ready. Click it to speak, and drag it to move it.") {
            Toggle("Mark on the edge of the screen", isOn: $choice.isShown).toggleStyle(.switch).tint(Palette.accent)
        }
        if choice.isShown {
            Setting(title: "Which edge") {
                Picker("Which edge", selection: $choice.spot.edge) {
                    Text("Left").tag(ScreenEdge.left)
                    Text("Right").tag(ScreenEdge.right)
                    Text("Bottom").tag(ScreenEdge.bottom)
                }
            }
        }
    }
}
