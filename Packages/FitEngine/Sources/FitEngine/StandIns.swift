import Foundation

public extension Occasion {
    /// What the closet is dressed as when it can't dress this occasion at all (`Rules.occasionGap`), in the order
    /// they are tried: each a step down in formality. Nadav's closet has no dress trousers, dress shoes or tailored
    /// jacket, and every Formal day was empty; he chose to keep Formal strict and see the outfits it can make
    /// under a note. Never a run, a hike or the beach in place of another: their kit isn't the closest to anything.
    var standIns: [Occasion] {
        switch self {
        case .formal: [.date, .smartCasual, .work, .casual]
        case .date, .work: [.smartCasual, .casual]
        case .smartCasual, .beach, .sport, .hike, .travel: [.casual]
        case .casual: []
        }
    }
}

public extension OutfitContext {
    /// The same day dressed as another occasion.
    func dressed(as occasion: Occasion) -> OutfitContext {
        var dressed = self
        dressed.occasion = occasion
        return dressed
    }
}

/// The outfits for a day as Today shows them (`OutfitGenerator.suggestions`), with what the closet lacks for the
/// occasion when that's why its own search found none. The search works the gap out to choose stand-ins; Today says
/// it above them, or on its empty card, without working it out again.
public struct Suggestions: Equatable, Sendable {
    public let outfits: [ScoredOutfit]
    /// What the closet lacks for the occasion asked for (`Rules.occasionGap`). Nil when its own search found
    /// outfits, when it lacks nothing for the occasion, and when it lacks a basic (`Rules.missingBasics`): the way
    /// forward there is adding clothes, whatever the occasion.
    public let gap: OccasionGap?

    public init(outfits: [ScoredOutfit], gap: OccasionGap? = nil) {
        self.outfits = outfits
        self.gap = gap
    }
}

public extension OutfitGenerator {
    /// The outfits for a context, as Today shows them. When none can be had because the closet lacks what the
    /// occasion takes, the closest the closet can make instead: the outfits of the first of the occasion's
    /// `standIns` that has any warm enough for the day, or, with none warm enough anywhere, the warmest of the first
    /// that has any. Each is searched as its own occasion in full (taste, the piece asked for, extras), and they are
    /// marked with it (`ScoredOutfit.standIn`). Two occasions are never mixed in one list. They are shown closest to
    /// the occasion asked for first, and by their score as it between equally close ones (`chosen`).
    func suggest(
        from closet: [Item],
        context: OutfitContext,
        limit: Int = 5,
        mustInclude: Item? = nil
    ) -> [ScoredOutfit] {
        suggestions(from: closet, context: context, limit: limit, mustInclude: mustInclude).outfits
    }

    /// `suggest`, with the gap that sent it to the stand-ins, or that left it with nothing.
    func suggestions(
        from closet: [Item],
        context: OutfitContext,
        limit: Int = 5,
        mustInclude: Item? = nil
    ) -> Suggestions {
        let strict = strictSuggestions(from: closet, context: context, limit: limit, mustInclude: mustInclude)
        guard strict.isEmpty, let gap = Self.gap(in: closet, context: context) else {
            return Suggestions(outfits: strict)
        }
        var tooCold: [ScoredOutfit] = []
        for occasion in context.occasion.standIns {
            let found = shownOutfits(
                from: closet,
                context: context.dressed(as: occasion),
                limit: limit,
                mustInclude: mustInclude,
                closestTo: context
            )
            .map { $0.standingIn(occasion) }
            if found.contains(where: \.isWarmEnough) {
                return Suggestions(outfits: found, gap: gap)
            }
            if tooCold.isEmpty {
                tooCold = found
            }
        }
        return Suggestions(outfits: tooCold, gap: gap)
    }

    /// The occasions tried in place of the context's when its own search finds nothing: none unless the closet
    /// lacks what the occasion takes. A closet missing a basic (no shoes at all) can't make any outfit, and gets no
    /// stand-ins: the way forward there is adding clothes.
    static func standIns(in closet: [Item], context: OutfitContext) -> [Occasion] {
        gap(in: closet, context: context) == nil ? [] : context.occasion.standIns
    }

    /// What the closet lacks for the occasion, unless it lacks a basic and so can't make any outfit at all.
    private static func gap(in closet: [Item], context: OutfitContext) -> OccasionGap? {
        guard Rules.missingBasics(in: closet).isEmpty else { return nil }
        return Rules.occasionGap(in: closet, context: context)
    }
}
