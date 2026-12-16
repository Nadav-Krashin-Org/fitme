import FitEngine
import SwiftUI

/// An item being edited. `Item ==` is identity (same id), so SwiftUI would see an edited item as unchanged and skip
/// redrawing; this is equal only when every field matches.
struct EditableItem: Equatable {
    var item: Item

    init(_ item: Item) {
        self.item = item
    }

    static func == (lhs: EditableItem, rhs: EditableItem) -> Bool {
        lhs.item.hasSameDetails(as: rhs.item)
    }
}

/// Form sections for editing an item's tags. Used when reviewing a new item and when editing an existing one.
struct ItemEditorSections: View {
    @Binding var item: Item
    /// Set on the item screen only: a top gets a Sleeves row, where the owner says what the name doesn't. A piece
    /// under review has nobody's correction yet.
    var editsSleeves = false
    /// Set on the item screen only, for a piece with a photo of its back: rows for how the back looks.
    var backLook: BackLookEdit?
    /// Set on the item screen only: the Colors row names the colors and opens a picker. Review and Store Check show
    /// the colors as they were measured.
    var editColors: (() -> Void)?

    var body: some View {
        Group {
            Section("Item") {
                LabeledContent("Name") {
                    TextField("Name", text: $item.name, prompt: Text("Navy crewneck sweater"))
                        .multilineTextAlignment(.trailing)
                }
                Picker("Category", selection: $item.category) {
                    ForEach(ItemCategory.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                LabeledContent("Type") {
                    TextField("Type", text: subcategory, prompt: Text("e.g. chinos"))
                        .multilineTextAlignment(.trailing)
                }
                if editsSleeves, item.category == .top {
                    Picker("Sleeves", selection: $item.ownerSleeve) {
                        Text(Self.sleevesFromName(of: item)).tag(Sleeve?.none)
                        ForEach(Sleeve.pickerOrder, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }
                }
            }

            Section("Look") {
                Picker("Pattern", selection: $item.pattern) {
                    ForEach(ItemPattern.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if item.category.hasFit {
                    fit
                }
                if item.category.isAdornment {
                    Picker("Metal", selection: $item.metal) {
                        Text("Not sure").tag(MetalTone?.none)
                        ForEach(MetalTone.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }
                }
                Toggle(isOn: $item.isStatement) {
                    Text("Statement piece")
                    Text("Draws the eye on its own. FitMe prefers one in an outfit, not two.")
                }
                if let backLook {
                    BackLookRows(edit: backLook, front: item)
                }
                // Not for metal: what a photo measures on it is a reflection, and its Metal says what it looks like.
                if let editColors, !item.isJudgedByMetal {
                    colorsRow(editColors)
                } else if !item.colors.isEmpty, !item.isJudgedByMetal {
                    LabeledContent("Colors") {
                        HStack(spacing: 4) {
                            ForEach(item.colors, id: \.hex) { color in
                                Circle()
                                    .fill(color.swiftUIColor)
                                    .overlay(Circle().strokeBorder(.secondary.opacity(0.4)))
                                    .frame(width: 22, height: 22)
                                    .accessibilityLabel("\(color.hex), \(Int(color.proportion * 100)) percent")
                            }
                        }
                    }
                }
            }

            Section("When to wear") {
                // Words only: the numbers are the engine's, and "4 · Dressy" asked people to learn a scale.
                Picker("Dress code", selection: $item.formality) {
                    ForEach(1 ... 5, id: \.self) { Text(ScaleLabels.formality($0)).tag($0) }
                }
                Picker("Warmth", selection: $item.warmth) {
                    ForEach(1 ... 5, id: \.self) { Text(ScaleLabels.warmth($0)).tag($0) }
                }
                Picker("Fabric", selection: $item.fabric) {
                    Text("Unknown").tag(Fabric?.none)
                    ForEach(Fabric.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                Toggle("Water resistant", isOn: $item.waterResistant)
            }

            Section("Style") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(StyleTag.allCases, id: \.self) { tag in
                            ChipButton(title: tag.title, isOn: item.styleTags.contains(tag)) { toggle(tag) }
                        }
                    }
                }
            }
        }
        .editorialRow()
        .tint(Theme.terracotta)
    }

    private func colorsRow(_ edit: @escaping () -> Void) -> some View {
        let line = Self.colorsLine(for: item)
        return Button(action: edit) {
            LabeledContent {
                HStack(spacing: 6) {
                    Text(line)
                        .multilineTextAlignment(.trailing)
                    Image(systemName: "chevron.right")
                        .font(.footnote)
                }
                .foregroundStyle(Theme.inkMuted)
            } label: {
                HStack(spacing: 8) {
                    Text("Colors")
                    HStack(spacing: -4) {
                        ForEach(item.trustedColors, id: \.hex) { color in
                            Circle()
                                .fill(color.swiftUIColor)
                                .overlay(Circle().strokeBorder(Theme.line))
                                .frame(width: 16, height: 16)
                        }
                    }
                }
                .foregroundStyle(Theme.ink)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colors")
        .accessibilityValue(line)
        .accessibilityHint("Opens the colors to choose from")
        .accessibilityAddTraits(.isButton)
    }

    /// In the open and one tap to change, not a menu: "Regular" is also what a piece gets when nobody looked, and a
    /// photo of a piece lying flat doesn't always show its cut.
    private var fit: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Fit")
            Picker("Fit", selection: $item.fit) {
                ForEach(Fit.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(Self.fitNote(for: item.category))
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    /// The silhouette is judged between the top and the trousers, so only they are told about it.
    static func fitNote(for category: ItemCategory) -> String {
        let cut = "How it's cut to sit on you."
        return category == .top || category == .bottom
            ? cut + " FitMe balances a loose piece with a fitted one."
            : cut
    }

    /// The Sleeves row's first choice, which leaves it to the name and type and says what they give: "From its name
    /// (Long sleeves)". A plain "White shirt" says neither.
    static func sleevesFromName(of item: Item) -> String {
        "From its name (\(item.sleeveFromWords?.title ?? "not clear"))"
    }

    /// The Colors row: the families the closet's filter finds the piece by, "Dark brown and white".
    static func colorsLine(for item: Item) -> String {
        let families = item.shownColorFamilies
        guard !families.isEmpty else { return "Not set" }
        return families.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            .capitalizingFirstLetter
    }

    private var subcategory: Binding<String> {
        Binding(
            get: { item.subcategory ?? "" },
            set: { item.subcategory = $0.isEmpty ? nil : $0 }
        )
    }

    private func toggle(_ tag: StyleTag) {
        if item.styleTags.contains(tag) {
            item.styleTags.remove(tag)
        } else {
            item.styleTags.insert(tag)
        }
    }
}

#if DEBUG
#Preview {
    @Previewable @State var item = PreviewData.items[0]
    Form { ItemEditorSections(item: $item) }
}
#endif
