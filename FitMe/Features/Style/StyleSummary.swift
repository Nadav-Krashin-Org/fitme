import FitEngine
import Foundation
import SwiftUI

/// What Your style shows about a profile and a closet, worked out apart from the screen so it can be tested.
enum StyleSummary {
    /// The colors the closet's clothes and shoes come in, by each piece's main color: the colors a choice can do
    /// something about today. The families are the app's own, so "beige" chinos may count under khaki.
    static func closetColors(in closet: [Item]) -> Set<ColorFamily> {
        Set(closet.filter(\.category.isCore).compactMap { $0.primaryColor?.family })
    }

    /// How the closet's clothes are cut, as tagged: the pieces a fit leaning has to work with. "Regular" is also
    /// what a piece says when nobody looked.
    struct FitCounts: Equatable {
        var fitted = 0
        var regular = 0
        var relaxed = 0

        var total: Int {
            fitted + regular + relaxed
        }

        func count(for leaning: FitLeaning) -> Int {
            leaning == .fitted ? fitted : relaxed
        }

        /// Pieces cut the opposite way, which the leaning counts against.
        func count(against leaning: FitLeaning) -> Int {
            leaning == .fitted ? relaxed : fitted
        }
    }

    /// Clothes only: shoes and accessories have no fit.
    static func fitCounts(in closet: [Item]) -> FitCounts {
        closet.filter(\.category.hasFit).reduce(into: FitCounts()) { counts, piece in
            if FitLeaning.fitted.likes(piece.fit) {
                counts.fitted += 1
            } else if FitLeaning.relaxed.likes(piece.fit) {
                counts.relaxed += 1
            } else {
                counts.regular += 1
            }
        }
    }

    /// Under "Set the fit of your pieces": how many still say Regular, which is also what a piece says when nobody
    /// set its fit.
    static func regularLine(_ counts: FitCounts) -> String {
        switch counts.regular {
        case 0: "Every piece has its fit set"
        case counts.total: "All \(counts.total) are marked Regular, the default"
        default: "\(counts.regular) of \(counts.total) are still marked Regular, the default"
        }
    }

    /// Said under the fit choice when no piece is tagged that way, so nothing can move up for it yet. Pieces cut
    /// the opposite way still move down, and then it doesn't claim that nothing changes.
    static func fitHint(_ leaning: FitLeaning?, counts: FitCounts) -> String? {
        guard let leaning, counts.total > 0, counts.count(for: leaning) == 0 else { return nil }
        let none = "None of your pieces is tagged \(leaning.title.lowercased()) yet, so "
        return none + (counts.count(against: leaning) == 0
            ? "this changes nothing until some are."
            : "no outfit can move up for it. Outfits with pieces cut the other way move down.")
    }

    /// On a suggestion the fit the user likes counted for: "Matches the relaxed fit you like". From what the engine
    /// reports (`ScoreBreakdown.fitPoints`, and the leaning it was scored with); nothing is worked out here. Nil
    /// when the card was scored for another leaning than today's, as right after the user switched.
    static func fitNote(for breakdown: ScoreBreakdown, leaning: FitLeaning?) -> String? {
        guard let leaning, breakdown.fitLeaning == leaning, breakdown.fitPoints > 0.05 else { return nil }
        return "Matches the \(leaning.title.lowercased()) fit you like"
    }

    /// Under an outfit whose mid layer is cut looser than the jacket over it: the engine counts that against the
    /// outfit, but still suggests it when it ranks well enough or is the warmest the closet has. Whether it's looser
    /// is the engine's call (`OutfitScorer.layerFit`). The warmth reason is given only for an outfit from the
    /// too-cold fallback, which picks by warmth; on any other day nothing on screen says why it was chosen.
    static func layerNote(for outfit: Outfit, isWarmEnough: Bool = true) -> String? {
        guard let layer = outfit.midLayer, let jacket = outfit.outerwear, OutfitScorer.layerFit(outfit) < 1 else {
            return nil
        }
        let note = "The \(layer.name.lowercased()) is cut looser than the \(jacket.name.lowercased()) over it."
        return isWarmEnough ? note : note + " It's here for its warmth."
    }

    /// The clothes in the order the fit list shows them. A piece already listed (`keeping`) stays where it is, so
    /// a row doesn't move when its fit is changed; one no longer in the closet, or no longer clothing, drops out.
    /// New pieces follow: the ones tagged Regular first (nobody may have looked at them), tops and bottoms before
    /// the rest (their fit is what a silhouette is made of), then by name.
    static func fitListOrder(_ closet: [Item], keeping listed: [String] = []) -> [String] {
        let kinds: [ItemCategory] = [.top, .bottom, .onePiece, .midLayer, .outerwear]
        let place = { (piece: Item) in
            (piece.fit == .regular ? 0 : 1, kinds.firstIndex(of: piece.category) ?? kinds.count, piece.name, piece.id)
        }
        let clothes = closet.filter(\.category.hasFit)
        let present = Set(clothes.map(\.id))
        let kept = listed.filter(present.contains)
        let new = clothes.filter { !kept.contains($0.id) }.sorted { place($0) < place($1) }.map(\.id)
        return kept + new
    }

    /// Up to `limit` of the user's outfits that wear a pairing's two colors, from lists of item ids (saved outfits
    /// first, then worn ones), each outfit once. They illustrate the pairing; they aren't where it was learned.
    static func outfits(
        showing pairing: ColorPairing,
        profile: StyleProfile,
        among itemIDLists: [[String]],
        itemsByID: [String: Item],
        limit: Int = 2
    ) -> [Outfit] {
        var seen = Set<String>()
        var found: [Outfit] = []
        for ids in itemIDLists where found.count < limit {
            guard let outfit = Outfit(orderedIDs: ids, item: { itemsByID[$0] }) else { continue }
            if profile.shows(pairing, in: outfit), seen.insert(outfit.id).inserted {
                found.append(outfit)
            }
        }
        return found
    }

    /// An outfit hidden with ✕: the id it was hidden under, and the outfit as its pieces are now, to show. The two
    /// ids differ once a piece was moved to another category, and bringing it back goes by the first.
    struct HiddenOutfit: Identifiable, Equatable {
        let id: String
        let outfit: Outfit
    }

    /// The outfits hidden with ✕ whose every piece is still in the closet.
    static func hiddenOutfits(_ profile: StyleProfile, itemsByID: [String: Item]) -> [HiddenOutfit] {
        profile.rejectedOutfitIDs.sorted().compactMap { id in
            guard let pieces = pieceIDs(ofHidden: id, inCloset: { itemsByID[$0] != nil }),
                  let outfit = Outfit(orderedIDs: pieces, item: { itemsByID[$0] })
            else { return nil }
            return HiddenOutfit(id: id, outfit: outfit)
        }
    }

    /// How many of those there are, from the closet's ids alone: for a line that only says the number, without
    /// building every piece.
    static func hiddenCount(_ profile: StyleProfile, closetIDs: Set<String>) -> Int {
        profile.rejectedOutfitIDs.count { pieceIDs(ofHidden: $0, inCloset: closetIDs.contains) != nil }
    }

    /// The pieces an outfit was hidden under, when every one of them is still in the closet.
    private static func pieceIDs(ofHidden id: String, inCloset: (String) -> Bool) -> [String]? {
        let ids = id.split(separator: "+").map(String.init)
        return !ids.isEmpty && ids.allSatisfy(inCloset) ? ids : nil
    }

    /// One line for the link to Your style: "women's clothes · 2 colors you love, 1 you avoid · 3 learned pairings ·
    /// 2 hidden outfits". Whose clothes comes first, once it's chosen.
    static func line(for profile: StyleProfile, hiddenCount: Int, on date: Date = .now) -> String {
        let preferences = profile.preferences
        let learned = profile.colorPairings(on: date)
        var parts: [String] = []
        if !preferences.lovedColors.isEmpty {
            parts.append(counted(preferences.lovedColors.count, "color") + " you love")
        }
        if !preferences.avoidedColors.isEmpty {
            parts.append(
                parts.isEmpty ? counted(preferences.avoidedColors.count, "color") + " you avoid"
                    : "\(preferences.avoidedColors.count) you avoid"
            )
        }
        var line = parts.joined(separator: ", ")
        var rest: [String] = []
        if !preferences.styles.isEmpty {
            rest.append(preferences.styles.map(\.title).sorted().joined(separator: ", ").lowercased())
        }
        if let fit = preferences.fit {
            rest.append("\(fit.title.lowercased()) fit")
        }
        let pairings = learned.liked.count + learned.disliked.count
        if pairings > 0 {
            rest.append(counted(pairings, "learned pairing"))
        }
        if hiddenCount > 0 {
            rest.append(counted(hiddenCount, "hidden outfit"))
        }
        line = ([preferences.wardrobe?.clothes ?? "", line] + rest).filter { !$0.isEmpty }
            .joined(separator: " · ")
        return line.isEmpty ? "Tell FitMe the colors you love and avoid, and see what it learned." : line
    }

    /// "1 color", "3 colors".
    private static func counted(_ count: Int, _ singular: String) -> String {
        "\(count) \(singular)\(count == 1 ? "" : "s")"
    }
}

extension FeedbackRecorder {
    /// The stated taste, for the editor. It reads what is stored each time it is asked, so several edits made
    /// through one copy of it (taps in the styles list, before the screen behind it has redrawn) all land.
    var statedTaste: Binding<StylePreferences> {
        Binding(get: { profile().preferences }, set: { setPreferences($0) })
    }
}
