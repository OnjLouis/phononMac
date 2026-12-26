import SwiftUI

struct SteppedPicker<Choice, ID: Equatable, PickerView: View>: View {
    let title: String
    let choices: [Choice]
    let selection: ID
    let id: KeyPath<Choice, ID>
    let name: (Choice) -> String
    let select: (Choice) -> Void
    @ViewBuilder let picker: () -> PickerView

    static func adjacent(in choices: [Choice], selection: ID, id: KeyPath<Choice, ID>, by offset: Int) -> Choice? {
        guard choices.count > 1,
              let current = choices.firstIndex(where: { $0[keyPath: id] == selection }) else { return nil }
        return choices[(current + offset + choices.count) % choices.count]
    }

    var body: some View {
        HStack {
            step(-1, direction: "Previous", symbol: "chevron.left")
            picker().frame(minWidth: 0, maxWidth: .infinity).clipped()
            step(1, direction: "Next", symbol: "chevron.right")
        }
    }

    private func step(_ offset: Int, direction: String, symbol: String) -> some View {
        let target = Self.adjacent(in: choices, selection: selection, id: id, by: offset)
        let action = PhononText.localized("\(direction) \(title)")
        let label = target.map { "\(action): \(name($0))" } ?? action
        return Button {
            if let target { select(target) }
        } label: {
            Label(label, systemImage: symbol).labelStyle(.iconOnly)
                .frame(minWidth: 32, minHeight: 32)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .disabled(target == nil)
    }
}
