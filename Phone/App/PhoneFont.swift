import SwiftUI
import UIKit

extension Font {
    static func system(size: CGFloat) -> Font { system(size: size, weight: .regular) }

    static func system(size: CGFloat, weight: Font.Weight) -> Font {
        let size = size < 30 ? size * 1.16 : size
        let font = UIFont.systemFont(ofSize: size, weight: weight.forUIKit)
        return Font(UIFontMetrics(forTextStyle: .body).scaledFont(for: font, maximumPointSize: size * 1.6))
    }
}

extension Font.Weight {
    fileprivate var forUIKit: UIFont.Weight {
        switch self {
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        default: .regular
        }
    }
}
