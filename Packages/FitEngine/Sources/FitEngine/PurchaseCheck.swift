import Foundation

/// What one piece would do for a closet, judged before it's bought: the new outfits it makes, what it goes with, and
/// what's already owned that does the same job.
public enum PurchaseCheck: Sendable {
    /// A kind of piece outfits don't use yet (a generic accessory: sunglasses, gloves, a tie).
    case unstyled
    /// Even with the piece, the closet can't make an outfit to judge it against: these are missing
    /// (`Rules.missingBasics`).
    case closetTooThin(missing: [ItemCategory])
    case judged(PurchaseFit)
}

/// How a piece fits with a closet. Counts are of what the outfit search found, so they're estimates, but the same
/// closet and piece always give the same answer.
public struct PurchaseFit: Sendable {
    /// An extra (bag, hat, scarf, belt, watch, jewelry) finishes outfits and never makes a new one.
    public let isExtra: Bool
    /// Looks on typical days the closet can't already make, near-copies of owned pieces aside. Zero for an extra.
    public let newOutfits: Int
    /// Distinct looks it's part of on typical days, new or not. For an extra, the looks it can finish.
    public let goesWith: Int
    /// Distinct looks the closet makes without it: what `goesWith` is a share of, for an extra.
    public let closetLooks: Int
    /// Closet item ids it's worn with across all those outfits, the most looks together first.
    public let pairsWith: [String]
    /// Hard-to-style pieces it gives new outfits to. None for an extra, which finishes outfits and makes none.
    public let rescues: [String]
    /// Owned pieces that play the same part.
    public let similar: [Item]
    /// A few outfits that include it, new ones first, each with its kind of day.
    public let examples: [GapExample]

    public init(
        isExtra: Bool,
        newOutfits: Int,
        goesWith: Int,
        closetLooks: Int,
        pairsWith: [String],
        rescues: [String],
        similar: [Item],
        examples: [GapExample]
    ) {
        self.isExtra = isExtra
        self.newOutfits = newOutfits
        self.goesWith = goesWith
        self.closetLooks = closetLooks
        self.pairsWith = pairsWith
        self.rescues = rescues
        self.similar = similar
        self.examples = examples
    }
}

public extension ClosetAnalyzer {
    /// Judges one piece against a closet's baseline (`baseline(for:)`, worked out once for the closet). The piece
    /// needs an id the closet doesn't use.
    func consider(_ candidate: Item, baseline: Baseline) -> PurchaseCheck {
        guard candidate.category.isStyled else { return .unstyled }
        let missing = Self.missingBasics(for: candidate, in: baseline.pieces)
        guard missing.isEmpty else { return .closetTooThin(missing: missing) }
        let piece = Self.wearable([candidate])[0]
        return .judged(piece.category.isExtra ? extra(piece, baseline: baseline) : clothing(piece, baseline: baseline))
    }

    /// What the closet lacks for the candidate to be worn (`Rules.missingBasics`), with one difference: a top or a
    /// bottom needs its other half and shoes whatever one-pieces there are, since a dress doesn't make a shirt
    /// wearable. A bag or a coat goes with a dress and shoes, as before.
    private static func missingBasics(for candidate: Item, in closet: [Item]) -> [ItemCategory] {
        let pieces = closet + [candidate]
        guard [.top, .bottom].contains(candidate.category) else { return Rules.missingBasics(in: pieces) }
        return [ItemCategory.top, .bottom, .shoes].filter { needed in !pieces.contains { $0.category == needed } }
    }

    /// A shop's light and a room's light change how light a piece looks far more than its hue: the same white
    /// sneakers measure #D8D8D8 under one and #F4F4F2 under the other. So lightness is allowed to differ this much in
    /// OKLab...
    internal static let samePartLightness = 0.12
    /// ...while the color itself (the a/b plane) may barely move: pink and light blue oxfords are about as light as
    /// each other and differ here (0.09), and navy is told from black by its blue (0.05).
    internal static let samePartHue = 0.04

    /// Whether two measured colors are one color seen in different light.
    internal static func isSameColor(_ one: ItemColor, _ other: ItemColor) -> Bool {
        let (x, y) = (one.lab, other.lab)
        return abs(x.L - y.L) <= samePartLightness && hypot(x.a - y.a, x.b - y.b) <= samePartHue
    }

    /// The owned pieces a shop piece would stand in for: the same kind (category, skirt or not, pattern, statement
    /// or not), about as dressy and warm, and the same color in any light. Stricter than `owns`, which picks staples
    /// to suggest and may be broad:
    /// here a match takes away the new outfits a piece would make, so a plain black tee isn't "like" a graphic one
    /// that smart casual won't have. Without a measured color, the same type of piece (an exact copy tagged without
    /// colors) still counts. A watch or jewelry judged by its metal (`Item.isJudgedByMetal`) is never compared by the
    /// colors measured on it, which are reflections: the same metal is the same color; an unknown metal could be any,
    /// so the same type of piece counts; and one with no metal, judged by its colors, is never like one with metal.
    ///
    /// The same from behind too (`Item.seenFromBehind`): a plain tee with a print across the shoulders is kept out
    /// of days a plain one is worn on, so it isn't like a shop piece, which has only the look its photo shows. Two
    /// pieces with the same back are alike.
    /// In closet order.
    internal static func playingTheSamePart(in closet: [Item], as candidate: Item) -> [Item] {
        closet.filter { item in
            guard item.category == candidate.category, item.isSkirt == candidate.isSkirt,
                  item.pattern == candidate.pattern, item.isStatement == candidate.isStatement,
                  item.seenFromBehind.pattern == candidate.seenFromBehind.pattern,
                  item.seenFromBehind.isStatement == candidate.seenFromBehind.isStatement,
                  abs(item.formality - candidate.formality) <= 1, abs(item.warmth - candidate.warmth) <= 1
            else { return false }
            switch (item.isJudgedByMetal, candidate.isJudgedByMetal) {
            case (true, true):
                guard let metal = item.metal, let other = candidate.metal else {
                    return item.subcategory == candidate.subcategory
                }
                return metal == other
            case (true, false), (false, true):
                return false
            case (false, false):
                guard let color = candidate.primaryColor else { return item.subcategory == candidate.subcategory }
                return item.primaryColor.map { isSameColor($0, color) } ?? false
            }
        }
    }

    /// A dressing is new when the closet can't make it, and couldn't with an owned piece that plays the same part in
    /// the candidate's place either: a look key holds item ids, so an identical shoe with a fresh id would otherwise
    /// make every look "new". Layers aren't in the look key, so for a coat a new dressing is a look made wearable on
    /// a day it couldn't be worn before, and an owned coat like it already covers that day.
    ///
    /// The outfit with the owned piece in its place is also judged directly, not only looked up: ties are broken by
    /// item id, so a copy's search can keep an outfit the owned piece's search cut from the beam (a copy of the
    /// demo closet's beige chinos came out with one "new" outfit). The owned piece must suit the day itself: navy
    /// shorts don't cover new navy chinos on a day too cool for shorts.
    private func clothing(_ candidate: Item, baseline: Baseline) -> PurchaseFit {
        let similar = Self.playingTheSamePart(in: baseline.pieces, as: candidate)
        let typicalDays = Self.typicalDays(for: baseline.wardrobe)
        let isCovered = { (dressing: Dressing, outfit: Outfit) in
            let context = typicalDays[dressing.day]
            return baseline.outfits[dressing] != nil || similar.contains { owned in
                guard Rules.isEligible(owned, for: context) else { return false }
                let swapped = Outfit(items: outfit.items.map { $0 == candidate ? owned : $0 })
                return baseline.outfits[Dressing(day: dressing.day, look: Self.lookKey(swapped))] != nil
                    || isGood(swapped, on: context)
            }
        }

        var judged: [Dressing: Bool] = [:]
        var partners: [String: Set<Dressing>] = [:]
        var bestNew: [Int: Outfit] = [:]
        var bestOther: [Int: Outfit] = [:]
        for (dressing, scored) in goodOutfits(
            with: candidate,
            in: baseline.pieces + [candidate],
            wardrobe: baseline.wardrobe
        ) {
            for item in scored.outfit.items where item != candidate {
                partners[item.id, default: []].insert(dressing)
            }
            // A look can come out twice for one day (with and without a layer); its best outfit decides, once.
            guard judged[dressing] == nil else { continue }
            let isNew = !isCovered(dressing, scored.outfit)
            judged[dressing] = isNew
            if isNew {
                bestNew[dressing.day] = bestNew[dressing.day] ?? scored.outfit
            } else {
                bestOther[dressing.day] = bestOther[dressing.day] ?? scored.outfit
            }
        }
        let pairsWith = Self.mostFirst(partners.mapValues(\.count))
        // Only new outfits give a hard-to-style piece something it didn't have.
        let inNewOutfits = { (id: String) in partners[id]?.contains { judged[$0] == true } == true }
        return PurchaseFit(
            isExtra: false,
            newOutfits: judged.values.count(where: \.self),
            goesWith: Set(judged.keys.map(\.look)).count,
            closetLooks: baseline.totalLooks,
            pairsWith: pairsWith,
            rescues: pairsWith.filter { baseline.hardToStyle.contains($0) && inNewOutfits($0) },
            similar: similar,
            examples: Self.examples(new: bestNew, other: bestOther, wardrobe: baseline.wardrobe)
        )
    }

    /// Whether an outfit passes as `goodOutfits` would keep it.
    private func isGood(_ outfit: Outfit, on context: OutfitContext) -> Bool {
        Rules.violations(of: outfit, context: context).isEmpty
            && ScoredOutfit(outfit: outfit, breakdown: generator.scorer.score(outfit, context: context)).score
            >= scoreThreshold
    }

    /// An extra is judged against the closet's good outfits by the rules that choose extras (`Finishing`), with no
    /// fallback: a hat that suits no day isn't offered for the warmest one. It finishes looks; it never makes one.
    private func extra(_ extra: Item, baseline: Baseline) -> PurchaseFit {
        var partners: [String: Int] = [:]
        var bestPerDay: [Int: ScoredOutfit] = [:]
        var looks = Set<String>()
        let typicalDays = Self.typicalDays(for: baseline.wardrobe)
        for (dressing, outfits) in baseline.outfits {
            let context = typicalDays[dressing.day]
            let suited = outfits.filter { Finishing.suits(extra, $0.outfit, context: context) }
            guard let best = suited.min(by: OutfitGenerator.ranking) else { continue }
            looks.insert(dressing.look)
            // Every variant it suits counts its pieces, once for the look: a bag that suits a winter look under
            // either of two coats goes with both coats.
            for id in Set(suited.flatMap { $0.outfit.items.map(\.id) }) {
                partners[id, default: 0] += 1
            }
            // Ranked by score, then id: the same choice whatever order the looks come in.
            if let held = bestPerDay[dressing.day], OutfitGenerator.ranking(held, best) {
                continue
            }
            bestPerDay[dressing.day] = best
        }
        return PurchaseFit(
            isExtra: true,
            newOutfits: 0,
            goesWith: looks.count,
            closetLooks: baseline.totalLooks,
            pairsWith: Self.mostFirst(partners),
            rescues: [],
            similar: Self.playingTheSamePart(in: baseline.pieces, as: extra),
            examples: Self.examples(
                from: bestPerDay.mapValues { Outfit(items: $0.outfit.items + [extra]) },
                wardrobe: baseline.wardrobe
            )
        )
    }

    /// New outfits first, then others, each a different look where the closet allows.
    private static func examples(new: [Int: Outfit], other: [Int: Outfit], wardrobe: Wardrobe) -> [GapExample] {
        let shown = examples(from: new, wardrobe: wardrobe)
        let shownLooks = Set(shown.map { lookKey($0.outfit) })
        let more = examples(from: other.filter { !shownLooks.contains(lookKey($0.value)) }, wardrobe: wardrobe)
        return Array((shown + more).prefix(exampleLimit))
    }
}
