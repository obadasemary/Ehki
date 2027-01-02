import EhkiLibrary
import SwiftUI

struct FiveBars: View {
    let text: String

    private static let heights = [6.0, 13, 22, 11, 6]

    var body: some View {
        let arabic = LetterShare.arabicBars(in: text)
        HStack(spacing: 2) {
            ForEach(Self.heights.indices, id: \.self) { index in
                Capsule().fill(color(index, arabic)).frame(width: 3, height: Self.heights[index])
            }
        }
        .frame(width: 26, height: 26)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func color(_ index: Int, _ arabic: Int?) -> ThemeColor {
        guard let arabic else { return Palette.dim }
        return index >= LetterShare.bars - arabic ? Palette.arabic : Palette.english
    }
}
