import EhkiCore
import SwiftUI

struct LookStep: View {
    let model: AppModel

    private var edge: ScreenEdge? { model.settings.edgeMark.isShown ? model.settings.edgeMark.spot.edge : nil }

    var body: some View {
        let firstRun: FirstRun = model.firstRun
        IntroView(keys: model.settings.speakingKeys, edge: edge, isReplaying: firstRun.isReplaying) {
            if firstRun.isReplaying { firstRun.leave() } else { firstRun.goOn() }
        }
    }
}
