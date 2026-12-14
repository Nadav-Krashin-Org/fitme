import FitEngine
import SwiftUI

/// Sets a piece's colors by hand, for when the photo's were wrong: a main color, and a second if it has one. Opens
/// on the colors the piece goes by now.
struct ItemColorPicker: View {
    @Environment(\.dismiss) private var dismiss
    /// The owner's colors are on the piece, so the photo's can be brought back.
    let isOwnerPick: Bool
    let choose: (ColorEdit) -> Void

    /// What's chosen so far.
    @State private var choice: Choice
    /// What the picker opened on, kept for as long as it's open: a studio photo landing meanwhile changes the item the
    /// screen passes in, and Done must still compare against what the owner saw first.
    @State private var openedOn: Choice
    @ScaledMetric(relativeTo: .caption) private var column: CGFloat = 64

    /// A main color, and a second if there is one.
    struct Choice: Equatable {
        var main: ColorFamily?
        var second: ColorFamily?

        init(main: ColorFamily?, second: ColorFamily?) {
            self.main = main
            self.second = second
        }

        /// The piece's two main families, as the Colors row names them.
        init(_ item: Item) {
            let families = item.shownColorFamilies
            self.init(main: families.first, second: families.dropFirst().first)
        }
    }

    init(item: Item, isOwnerPick: Bool, choose: @escaping (ColorEdit) -> Void) {
        let opening = Choice(item)
        _choice = State(initialValue: opening)
        _openedOn = State(initialValue: opening)
        self.isOwnerPick = isOwnerPick
        self.choose = choose
    }

    /// What Done saves: the choice, when it differs from what the picker opened on. Nil otherwise, so opening and
    /// closing it doesn't turn the photo's colors into the owner's.
    static func edit(for choice: Choice, openedOn: Choice) -> ColorEdit? {
        guard let main = choice.main, choice != openedOn else { return nil }
        return .pick(main: main, second: choice.second)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(text: "Main color")
                        grid {
                            ForEach(ColorFamily.allCases, id: \.self) { family in
                                FamilyChoice(family: family, isOn: choice.main == family) { pickMain(family) }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(text: "Second color")
                        grid {
                            NoSecondColor(isOn: choice.second == nil) { choice.second = nil }
                            ForEach(ColorFamily.allCases.filter { $0 != choice.main }, id: \.self) { family in
                                FamilyChoice(family: family, isOn: choice.second == family) {
                                    choice.second = family
                                }
                            }
                        }
                    }
                    if isOwnerPick {
                        usePhotoColors
                    }
                }
                .padding(Theme.gutter)
            }
            .editorialCanvas()
            .navigationTitle("Colors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                        .disabled(choice.main == nil)
                }
            }
        }
    }

    private var usePhotoColors: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Use the photo's colors") {
                choose(.reset)
                dismiss()
            }
            .buttonStyle(.pill(.quiet))
            Text("Goes back to the colors measured from the piece's photo.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    private func grid(@ViewBuilder content: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: column), spacing: 8, alignment: .top)], spacing: 14) {
            content()
        }
    }

    /// A main color can't be the second too: picking the second one as main leaves no second.
    private func pickMain(_ family: ColorFamily) {
        choice.main = family
        if choice.second == family {
            choice.second = nil
        }
    }

    private func done() {
        if let edit = Self.edit(for: choice, openedOn: openedOn) {
            choose(edit)
        }
        dismiss()
    }
}

/// One family to choose: its swatch and name, ringed and checked when chosen, so the choice doesn't rest on color.
private struct FamilyChoice: View {
    let family: ColorFamily
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Circle()
                    .fill(family.swatch)
                    .overlay { Circle().strokeBorder(Theme.line, lineWidth: 1) }
                    .frame(width: 40, height: 40)
                    .padding(4)
                    .overlay { Circle().strokeBorder(Theme.terracotta, lineWidth: 2).opacity(isOn ? 1 : 0) }
                    .overlay(alignment: .bottomTrailing) { ChoiceCheck(isOn: isOn) }
                Text(family.title)
                    .font(.caption.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Theme.ink : Theme.inkMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(family.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The second color's "None": a piece of one color.
private struct NoSecondColor: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: "circle.slash")
                    .font(.title2)
                    .foregroundStyle(Theme.inkMuted)
                    .frame(width: 40, height: 40)
                    .padding(4)
                    .overlay { Circle().strokeBorder(Theme.terracotta, lineWidth: 2).opacity(isOn ? 1 : 0) }
                    .overlay(alignment: .bottomTrailing) { ChoiceCheck(isOn: isOn) }
                Text("None")
                    .font(.caption.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Theme.ink : Theme.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("No second color")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The check on a chosen swatch. A fixed size, like the swatch it sits on: the name below is what grows with the
/// text size.
private struct ChoiceCheck: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.onTerracotta)
            .frame(width: 20, height: 20)
            .background(Theme.terracotta, in: .circle)
            .opacity(isOn ? 1 : 0)
    }
}

#if DEBUG
#Preview {
    ItemColorPicker(item: PreviewData.items[0], isOwnerPick: true) { _ in }
}
#endif
