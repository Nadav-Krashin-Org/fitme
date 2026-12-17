import FitEngine
import SwiftUI

/// The versions of an outfit to pick from in its detail, each shown by its piece of `category` (or "Without it"):
/// those offered, then under "Not for today" the ones left out, dimmed, each with its reason. One that would repeat
/// or collide with a card on screen can't be picked; the others can, and are swapped in anyway.
struct SwapChoices: View {
    let offered: [ScoredOutfit]
    var leftOut: [LeftOut] = []
    let category: ItemCategory
    /// The piece being swapped, when one is and not an extra added: the one each version is shown by takes its place.
    var swapped: Item?
    /// The outfit as it is now.
    let outfit: Outfit
    let recordsByID: [String: ItemRecord]
    /// The occasion the versions were judged for, which their reasons name.
    var occasion: Occasion?
    let unit: TemperatureUnit
    let pick: (ScoredOutfit) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The line under a piece with nothing to swap it for, and nothing left out either. With versions left out the
    /// closet isn't short: "Not for today" says why each isn't offered.
    static func emptyNote(offered: [ScoredOutfit], leftOut: [LeftOut]) -> String? {
        offered.isEmpty && leftOut.isEmpty ? "Nothing else in your closet works here today." : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let note = Self.emptyNote(offered: offered, leftOut: leftOut) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.vertical, 8)
            }
            if !offered.isEmpty {
                choices(offered.map { ($0, nil) }, isTappable: { _ in true })
            }
            if !leftOut.isEmpty {
                Text("Not for today".uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.top, 6)
                    .accessibilityAddTraits(.isHeader)
                choices(leftOut.map { ($0.version, $0) }, isTappable: { $0?.isTappable ?? true })
            }
        }
    }

    private func choices(
        _ versions: [(ScoredOutfit, LeftOut?)],
        isTappable: @escaping (LeftOut?) -> Bool
    ) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                // Options for an extra are the same clothes, so they're told apart by everything worn.
                ForEach(versions, id: \.0.outfit.compositionID) { version, row in
                    Button { pick(version) } label: { tile(version, row: row) }
                        .buttonStyle(.plain)
                        .disabled(!isTappable(row))
                        .opacity(row == nil ? 1 : 0.55)
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func tile(_ option: ScoredOutfit, row: LeftOut?) -> some View {
        let replacement = swapped.map { OutfitDetailView.shownPiece(of: option.outfit, replacing: $0, in: outfit) }
            ?? option.outfit.allItems.first { $0.category == category }
        return VStack(spacing: 6) {
            if let replacement {
                ItemThumbnail(item: replacement, image: recordsByID[replacement.id]?.cutout, size: 84)
            } else {
                Image(systemName: "minus.circle")
                    .font(.title)
                    .foregroundStyle(Theme.inkMuted)
                    .frame(width: 84, height: 84)
                    .background(Theme.photoTile, in: .rect(cornerRadius: 17))
            }
            Text(replacement?.name ?? "Without it")
                .font(.caption)
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let row {
                // Whole at every text size: it is all a dimmed tile says about why it can't be offered.
                Text(row.reason.text(occasion: occasion, unit: unit))
                    .font(.caption2)
                    .foregroundStyle(Theme.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else if category.isCore {
                // An extra doesn't change the match, so there's nothing to compare.
                Text(option.matchTitle)
                    .font(.caption2)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        // Wider at the accessibility sizes, so a reason isn't a word a line.
        .frame(width: typeSize.isAccessibilitySize ? 180 : 96)
        .accessibilityElement(children: .combine)
    }
}
