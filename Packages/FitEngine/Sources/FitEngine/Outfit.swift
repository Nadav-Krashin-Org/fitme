import Foundation

/// Clothes worn together, with the extras that finish them.
public struct Outfit: Identifiable, Hashable, Sendable {
    /// The clothes and shoes, outermost first (the order a flat-lay collage stacks them). Rules and scores read these.
    public let items: [Item]
    /// The bag, hat, scarf and belt chosen to finish them, if any (`Finishing`).
    public let extras: [Item]

    /// Sorts the pieces into clothes and extras. Accessories that aren't styled yet are left out.
    public init(items: [Item]) {
        let ordered = items.sorted { ($0.category.layerOrder, $0.id) < ($1.category.layerOrder, $1.id) }
        self.items = ordered.filter(\.category.isCore)
        extras = ordered.filter(\.category.isExtra)
    }

    /// Everything worn: what a screen shows and what's stored.
    public var allItems: [Item] {
        items + extras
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

    public var top: Item? {
        item(in: .top)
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

    /// The piece that makes an outfit feel "different" from another: its top, or its one-piece.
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

    public init(outfit: Outfit, breakdown: ScoreBreakdown, coldCause: ColdCause?) {
        self.outfit = outfit
        self.breakdown = breakdown
        self.coldCause = coldCause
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
    /// looser than the jacket over it.
    public var rankScore: Double {
        breakdown.ranked
    }

    /// The score as people read it.
    public var rating: MatchRating {
        MatchRating(score: score)
    }

    /// The same score and warmth mark for the same clothes worn with other extras: extras change neither.
    public func wearing(_ finished: Outfit) -> ScoredOutfit {
        ScoredOutfit(outfit: finished, breakdown: breakdown, coldCause: coldCause)
    }

    /// The same clothes and extras, however they scored.
    public static func == (lhs: ScoredOutfit, rhs: ScoredOutfit) -> Bool {
        lhs.outfit == rhs.outfit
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
