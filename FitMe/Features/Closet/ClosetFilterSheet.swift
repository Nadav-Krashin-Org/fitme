import FitEngine
import SwiftUI

/// Narrows the closet by color, dress code, style and brand. Only choices the closet actually has are offered.
struct ClosetFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: ClosetFilter
    let options: ClosetFilter.Options
    /// Pieces the current filter shows, for the Done button.
    let matchingCount: Int
    /// The guide being shown, and where it opens.
    @State private var guide: DressCodeGuideView.Start?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    section("Color") {
                        ForEach(options.colors, id: \.self) { family in
                            colorChip(family)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        titleWithGuide("Dress code", label: "About dress codes and occasions", start: .top)
                        FlowLayout {
                            ForEach(options.formality, id: \.self) { level in
                                ChipButton(
                                    title: ScaleLabels.formality(level),
                                    isOn: filter.formality.contains(level)
                                ) {
                                    filter.formality.formSymmetricDifference([level])
                                }
                            }
                        }
                    }
                    // A closet with nothing tagged has no styles to offer, and an empty section would only puzzle.
                    if !options.styles.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            titleWithGuide("Style", label: "About styles and dress codes", start: .styles)
                            FlowLayout {
                                ForEach(options.styles, id: \.self) { style in
                                    ChipButton(title: style.title, isOn: filter.styles.contains(style)) {
                                        filter.styles.formSymmetricDifference([style])
                                    }
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(text: "Brand")
                        if options.brands.isEmpty {
                            Text("Brands show up here once you match pieces to their shop with Find online.")
                                .font(.callout)
                                .foregroundStyle(Theme.inkMuted)
                        } else {
                            FlowLayout {
                                ForEach(options.brands, id: \.self) { brand in
                                    ChipButton(title: brand, isOn: filter.brands.contains(brand)) {
                                        filter.brands.formSymmetricDifference([brand])
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(Theme.gutter)
            }
            .editorialCanvas()
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { filter.clearRefinements() }
                        .disabled(filter.refinementCount == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(matchingCount == 1 ? "Show 1 piece" : "Show \(matchingCount) pieces") { dismiss() }
                }
            }
            // The picks live in the closet's filter, not here, so they're kept while the guide is open.
            .sheet(item: $guide) { start in
                DressCodeGuideView(start: start)
            }
        }
    }

    /// The guide covers the dress codes and the styles both, so either section opens it, at its own part.
    private func titleWithGuide(_ title: String, label: String, start: DressCodeGuideView.Start) -> some View {
        HStack {
            SectionTitle(text: title)
            CircleIconButton(symbol: "info.circle", label: label) {
                guide = start
            }
        }
    }

    private func section(_ title: String, @ViewBuilder chips: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: title)
            FlowLayout { chips() }
        }
    }

    private func colorChip(_ family: ColorFamily) -> some View {
        let isOn = filter.colors.contains(family)
        return Button {
            filter.colors.formSymmetricDifference([family])
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(family.swatch)
                    .frame(width: 16, height: 16)
                    .overlay { Circle().strokeBorder(Theme.line, lineWidth: 1) }
                Text(family.title)
                    .font(.subheadline.weight(isOn ? .semibold : .regular))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isOn ? Theme.onTerracotta : Theme.inkMuted)
            .background(isOn ? Theme.terracotta : Theme.card, in: .capsule)
            .overlay(Capsule().strokeBorder(isOn ? .clear : Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
