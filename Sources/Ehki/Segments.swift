import SwiftUI

struct Segments<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let choices: [(value: Value, name: Text)]
    var isWide = false
    @FocusState private var isFocused: Bool
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.value, content: segment)
        }
        .padding(2)
        .background(Palette.ink.faded(0.08), in: .rect(cornerRadius: 8))
        .background(Palette.card, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.edge))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isFocused ? Palette.accent : .clear, lineWidth: 2))
        .focusable(interactions: .activate)
        .focused($isFocused)
        .focusEffectDisabled()
        #if os(macOS)
        .onMoveCommand(perform: move)
        #endif
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(choices, id: \.value) { $0.name.tag($0.value) }
            }
            .pickerStyle(.segmented)
        }
    }

    private func segment(_ choice: (value: Value, name: Text)) -> some View {
        let isChosen = choice.value == selection
        return choice.name
            .font(.system(size: 13, weight: isChosen ? .semibold : .regular))
            .lineLimit(1)
            .padding(.vertical, 3)
            .padding(.horizontal, isWide ? 4 : 13)
            .frame(maxWidth: isWide ? .infinity : nil)
            .background {
                if isChosen { RoundedRectangle(cornerRadius: 6).fill(Palette.card).shadow(color: .black.opacity(0.19), radius: 1.5, y: 1) }
            }
            .contentShape(.rect)
            .onTapGesture { selection = choice.value }
    }

    #if os(macOS)
    private func move(_ way: MoveCommandDirection) {
        guard let now = choices.firstIndex(where: { $0.value == selection }) else { return }
        let step = switch way {
        case .left: direction == .rightToLeft ? 1 : -1
        case .right: direction == .rightToLeft ? -1 : 1
        default: 0
        }
        guard step != 0, choices.indices.contains(now + step) else { return }
        selection = choices[now + step].value
    }
    #endif
}
