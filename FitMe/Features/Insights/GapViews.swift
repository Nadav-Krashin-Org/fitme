import FitEngine
import SwiftUI

/// A piece the closet lacks, what it would unlock, and the owned pieces it goes with. Opens examples. Each picture,
/// pressed and held, shows its piece up close: the staple's offers its examples, an owned piece's its screen. A tap
/// anywhere still opens the examples.
struct GapCard: View {
    let gap: GapSuggestion
    /// Whose clothes the closet holds: a women's closet sees the women's cut of a staple both wardrobes share.
    let wardrobe: Wardrobe
    let record: (String) -> ItemRecord?
    let onOpen: () -> Void
    /// Opens a closet piece's screen, from its preview's menu.
    let openItem: (String) -> Void

    /// How many of the pieces it goes with are pictured.
    private static let partnerLimit = 4

    var body: some View {
        let partners = gap.pairsWith.compactMap(record)
        let rescued = Self.list(gap.rescues.compactMap { record($0)?.name.lowercased() })
        let photo = StaplePhotos.cutout(for: gap.item.id, wardrobe: wardrobe)

        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 14) {
                    ItemThumbnail(item: gap.item, image: photo, size: 72)
                        .itemPreview(gap.item, image: photo, action: "See examples", systemImage: "square.grid.2x2") {
                            onOpen()
                        }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(gap.item.name)
                            .font(Theme.title(18))
                            .foregroundStyle(Theme.ink)
                        Badge(text: "Unlocks \(gap.newOutfits) new outfits", tint: (Theme.butter, Theme.butterInk))
                    }
                    Spacer(minLength: 0)
                }
                // Below the header, across the card: beside the photo four thumbnails don't fit a small phone.
                if !partners.isEmpty {
                    goesWith(partners)
                }
                if let rescued {
                    Text("More ways to wear your \(rescued).")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.sageInk)
                }
                Text("See outfits it would make")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.terracotta)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The card is part of the label, so a tap anywhere on it opens the examples.
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows example outfits")
    }

    /// The owned pieces it goes with, in pictures: the names alone didn't say much.
    private func goesWith(_ partners: [ItemRecord]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Goes with your")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            HStack(spacing: 6) {
                ForEach(partners.prefix(Self.partnerLimit)) { partner in
                    ItemThumbnail(item: partner.item, image: partner.cutout, size: 44)
                        .itemPreview(partner.item, image: partner.cutout) { openItem(partner.itemID) }
                }
                if partners.count > Self.partnerLimit {
                    Text("+\(partners.count - Self.partnerLimit)")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.inkMuted)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Self.list(partners.map { $0.name.lowercased() }).map { "Goes with your \($0)." } ?? "")
    }

    /// "a", "a and b", or "a, b and 3 more".
    static func list(_ names: [String]) -> String? {
        switch names.count {
        case 0: nil
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: "\(names[0]), \(names[1]) and \(names.count - 2) more"
        }
    }
}

/// A few of the outfits a suggested piece would make with the closet, so "unlocks 185 outfits" can be seen.
struct GapExamplesView: View {
    @Environment(\.dismiss) private var dismiss
    let gap: GapSuggestion
    /// Whose clothes the closet holds: a women's closet sees the women's cut of a staple both wardrobes share.
    let wardrobe: Wardrobe
    /// Cutout photo for a closet item id.
    let closetImage: (String) -> Data?

    /// What the screen says about the piece. Every staple in the catalog has a bundled photo; one without (an id
    /// the bundle lacks) shows a plain swatch, so there's no picture to explain.
    static func note(hasPhoto: Bool) -> String {
        "You don't own this yet. "
            + (hasPhoto ? "The picture shows the kind of piece, not a product to buy. " : "")
            + "Everything else in these outfits is from your closet."
    }

    /// The closet's photo, or the staple's own for the piece that isn't owned.
    private func image(_ itemID: String) -> Data? {
        closetImage(itemID) ?? StaplePhotos.cutout(for: itemID, wardrobe: wardrobe)
    }

    var body: some View {
        let photo = StaplePhotos.cutout(for: gap.item.id, wardrobe: wardrobe)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 14) {
                        ItemThumbnail(item: gap.item, image: photo, size: 72)
                        Text(Self.note(hasPhoto: photo != nil))
                            .font(.callout)
                            .foregroundStyle(Theme.inkMuted)
                    }
                    ForEach(gap.examples, id: \.outfit.id) { example in
                        GapExampleCard(example: example, image: image)
                    }
                }
                .padding(Theme.gutter)
            }
            .editorialCanvas()
            .navigationTitle("With \(gap.item.name.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// One example: the kind of day it's for, its flat-lay, and what's in it.
struct GapExampleCard: View {
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    let example: GapExample
    let image: (String) -> Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Badge(text: example.context.occasion.title, tint: Theme.tint(for: example.context.occasion))
                Text(Self.temperature(of: example, unit: temperatureUnit.unit))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
            OutfitCollage(outfit: example.outfit, image: image, height: 200)
            Text(OutfitCard.title(for: example.outfit))
                .font(Theme.title(17))
                .foregroundStyle(Theme.ink)
            OutfitPiecesCaption(outfit: example.outfit)
        }
        .card()
    }

    /// "around 20°": examples are for a kind of day, not today's forecast.
    static func temperature(of example: GapExample, unit: TemperatureUnit) -> String {
        "around \(unit.format(example.context.weather.feelsLikeC))"
    }
}

#if DEBUG
#Preview {
    if let gap = ClosetAnalyzer().analyze(Array(PreviewData.items.prefix(4))).gaps.first {
        // The analyzer above judges as menswear.
        GapExamplesView(gap: gap, wardrobe: .menswear, closetImage: { _ in nil })
            .environment(\.dependencies, .preview())
            .environment(PreviewData.temperatureUnit)
    }
}
#endif
