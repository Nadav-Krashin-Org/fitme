import Foundation

/// Clothes worn together, with the extras that finish them.
public struct Outfit: Identifiable, Hashable, Sendable {
    /// The top that's seen: the only one, or of two the one worn over the other (an open shirt over a tee).
    public let top: Item?
    /// The top worn under `top`, when two are worn.
    public let innerTop: Item?
    /// The clothes and shoes, outermost first (the order a flat-lay collage stacks them), with `top` before
    /// `innerTop`. Rules and scores read these.
    public let items: [Item]
    /// The bag, hat, scarf and belt chosen to finish them, if any (`Finishing`).
    public let extras: [Item]

    /// Sorts the pieces into clothes and extras. Accessories that aren't styled yet are left out.
    ///
    /// Of two tops the first given is the one worn over the other: which is which can't be told from the pieces (a
    /// short sleeve can go over a long one), so the order given is kept, and with it the order of `items`, of `id`
    /// and of every list of ids stored from them.
    public init(items: [Item]) {
        var clothes: [Item] = []
        var extras: [Item] = []
        for item in items {
            if item.category.isCore {
                Self.insert(item, into: &clothes)
            } else if item.category.isExtra {
                Self.insert(item, into: &extras)
            }
        }
        let firstTop = clothes.firstIndex { $0.category == .top }
        top = firstTop.map { clothes[$0] }
        innerTop = firstTop.flatMap { index in
            clothes.indices.contains(index + 1) && clothes[index + 1].category == .top ? clothes[index + 1] : nil
        }
        self.items = clothes
        self.extras = extras
    }

    /// Puts a piece where it is worn: after the pieces over it, and among its own kind by id, except that a top
    /// goes after the tops already there.
    private static func insert(_ item: Item, into pieces: inout [Item]) {
        let order = item.category.layerOrder
        let index = pieces.firstIndex { other in
            let otherOrder = other.category.layerOrder
            return otherOrder > order || (otherOrder == order && item.category != .top && other.id > item.id)
        }
        pieces.insert(item, at: index ?? pieces.endIndex)
    }

    /// An outfit as it was stored (saved, worn, planned for a trip day, hidden): `orderedIDs` in the order they were
    /// stored, which says which of two tops is worn over the other. A piece `item` no longer finds (deleted since) is
    /// left out. Nil when an id is listed twice: no outfit wears a piece twice, so the list isn't one.
    public init?(orderedIDs: [String], item: (String) -> Item?) {
        guard Set(orderedIDs).count == orderedIDs.count else { return nil }
        self.init(items: orderedIDs.compactMap(item))
    }

    /// The clothes with `piece` replaced where it is worn, so another top takes the place it had: over the tee, or
    /// under the shirt. With nil the piece is left out.
    public func clothes(replacing piece: Item, with replacement: Item?) -> [Item] {
        items.compactMap { $0 == piece ? replacement : $0 }
    }

    /// Everything worn: what a screen shows and what's stored.
    public var allItems: [Item] {
        items + extras
    }

    /// The pieces in the order they're put on and listed: base first (of two tops the one worn over, then the one
    /// under it), then layers from the inside out, then shoes, then the extras.
    public var wearingOrder: [Item] {
        [top ?? onePiece, innerTop, bottom, midLayer, outerwear, shoes].compactMap(\.self) + extras
    }

    /// The clothes and shoes, joined: extras finish an outfit without making it a different one, so a saved, worn or
    /// hidden outfit is the same outfit whatever bag goes with it.
    public var id: String {
        items.map(\.id).joined(separator: "+")
    }

    /// The clothes and the extras, joined: tells two versions of one outfit apart where they sit side by side.
    public var compositionID: String {
        allItems.map(\.id).joined(separator: "+")
    }

    public func item(in category: ItemCategory) -> Item? {
        items.first { $0.category == category }
    }

    public func items(in category: ItemCategory) -> [Item] {
        items.filter { $0.category == category }
    }

    public var bottom: Item? {
        item(in: .bottom)
    }

    public var onePiece: Item? {
        item(in: .onePiece)
    }

    public var midLayer: Item? {
        item(in: .midLayer)
    }

    public var outerwear: Item? {
        item(in: .outerwear)
    }

    public var shoes: Item? {
        item(in: .shoes)
    }

    /// The piece that makes an outfit feel "different" from another: its one-piece, or the top that's seen. The same
    /// shirt with and without a tee under it is one look; a tee on its own and under a shirt are two.
    public var baseKey: String {
        (onePiece ?? top)?.id ?? id
    }

    public func contains(_ item: Item) -> Bool {
        allItems.contains(item)
    }
}

/// Why an outfit that isn't warm enough for the day is offered all the same.
public enum ColdCause: Sendable {
    /// Nothing in the closet is warm enough: a coat is missing.
    case closet
    /// The closet has warm enough outfits, but none with the piece these were asked to be built around.
    case pieceAskedFor
}

public struct ScoredOutfit: Identifiable, Hashable, Sendable {
    public let outfit: Outfit
    public let breakdown: ScoreBreakdown
    /// Set for the warmest that can be offered on a day it is too cold for (see `OutfitGenerator.warmestFallback`):
    /// the outfit is right in every other way. Nil when it is warm enough.
    public let coldCause: ColdCause?
    /// Set when the closet can't dress the occasion asked for and this is one of the closest outfits it makes
    /// (`OutfitGenerator.suggest`): the occasion it was found as. Its score and rating are that occasion's, for its
    /// reasons and the replay; the app never shows them as a match for the occasion asked for. It isn't ordered by
    /// them: the closest outfits are ordered by how close they come to the occasion asked for, then by their score
    /// as it (`OutfitGenerator.chosen`).
    public let standIn: Occasion?
    /// Set for a version swapped in from "Not for today": why it wasn't offered, which its card says. It isn't marked
    /// too cold for it (`coldCause`): its reason says what's wrong, and the closet didn't fall short.
    public let forcedFor: SwapReason?
    /// Set for each extra swapped in from "Not for today", by its id: why it wasn't offered. Apart from `forcedFor`,
    /// which is about the clothes: another extra changes only its own. Only extras the outfit wears.
    public let forcedExtras: [String: SwapReason]

    public init(
        outfit: Outfit,
        breakdown: ScoreBreakdown,
        coldCause: ColdCause?,
        standIn: Occasion? = nil,
        forcedFor: SwapReason? = nil,
        forcedExtras: [String: SwapReason] = [:]
    ) {
        self.outfit = outfit
        self.breakdown = breakdown
        self.coldCause = coldCause
        self.standIn = standIn
        self.forcedFor = forcedFor
        let worn = Set(outfit.extras.map(\.id))
        self.forcedExtras = forcedExtras.filter { worn.contains($0.key) }
    }

    public init(outfit: Outfit, breakdown: ScoreBreakdown, isWarmEnough: Bool = true) {
        self.init(outfit: outfit, breakdown: breakdown, coldCause: isWarmEnough ? nil : .closet)
    }

    public var isWarmEnough: Bool {
        coldCause == nil
    }

    public var id: String {
        outfit.id
    }

    /// How good a match it is: what the rating shows and what packing requires.
    public var score: Double {
        breakdown.total
    }

    /// What it's ordered by among other outfits: the score, moved by the taste the user stated and by a mid layer
    /// looser than the jacket over it. Not for a stand-in (`standIn`): that is the occasion it was found as, and
    /// stand-ins are ordered as the occasion asked for.
    public var rankScore: Double {
        breakdown.ranked
    }

    /// The score as people read it.
    public var rating: MatchRating {
        MatchRating(score: score)
    }

    /// The same score, warmth mark and stand-in mark for the same clothes worn with other extras: extras change
    /// none of them. The reasons of the extras it still wears stay (`forcedExtras`).
    public func wearing(_ finished: Outfit) -> ScoredOutfit {
        ScoredOutfit(
            outfit: finished,
            breakdown: breakdown,
            coldCause: coldCause,
            standIn: standIn,
            forcedFor: forcedFor,
            forcedExtras: forcedExtras
        )
    }

    /// The same outfit, found as `occasion` in place of the occasion asked for.
    func standingIn(_ occasion: Occasion) -> ScoredOutfit {
        ScoredOutfit(
            outfit: outfit,
            breakdown: breakdown,
            coldCause: coldCause,
            standIn: occasion,
            forcedFor: forcedFor,
            forcedExtras: forcedExtras
        )
    }

    /// The same outfit swapped in from "Not for today", for `reason`: never marked too cold (`coldCause`).
    func forced(for reason: SwapReason) -> ScoredOutfit {
        ScoredOutfit(
            outfit: outfit, breakdown: breakdown, coldCause: nil, standIn: standIn, forcedFor: reason,
            forcedExtras: forcedExtras
        )
    }

    /// The same clothes and extras, however they scored, found for the same occasion. A stand-in and the same
    /// clothes found for the occasion itself differ: Today's list after a change from Formal to Date can hold the
    /// same outfits, and must be seen to change, or their cards would keep saying they are only the closest.
    public static func == (lhs: ScoredOutfit, rhs: ScoredOutfit) -> Bool {
        lhs.outfit == rhs.outfit && lhs.standIn == rhs.standIn
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(outfit)
    }
}

/// How good an outfit looks, in words: what the app shows instead of a percentage. Every outfit that passes `Rules`
/// scores between about 66 and 100, so a percentage read as high for everything.
///
/// Cut-offs from probing two closets (the demo closet and the test fixtures) on every occasion, from -5° to 35° in
/// 5° steps, dry and wet (2026-12-02). The best suggestion rated great in 68–78% of those days, and fair in at most 2%:
/// a run in freezing rain with only a field jacket. Swap options, which people compare, split about 45/40/15.
public enum MatchRating: Int, Comparable, CaseIterable, Sendable {
    case fair, good, great

    static let greatFrom = 90.0
    static let goodFrom = 82.0

    public init(score: Double) {
        self = score >= Self.greatFrom ? .great : score >= Self.goodFrom ? .good : .fair
    }

    public static func < (lhs: MatchRating, rhs: MatchRating) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
