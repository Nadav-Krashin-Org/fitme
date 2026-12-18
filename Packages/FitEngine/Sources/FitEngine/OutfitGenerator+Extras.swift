import Foundation

public extension OutfitGenerator {
    /// The outfit with each extra of a kind it doesn't wear that suits it, best fit first: all of them, or the best
    /// `limit` when one is given. What "Add a bag" offers, and what a bag can be swapped for. Empty when it already
    /// wears one of that kind. `coldCause` is why the outfit is offered though it's too cold, if it is; `standIn` the
    /// occasion it was found as, if it's a stand-in. Nothing when the clothes, as the closet has them now, can't take
    /// an extra (`SwapJudgment.clothesBlock`): a piece edited since to be too light for the warm coat over it.
    func additions(
        of category: ItemCategory,
        to outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        limit: Int? = nil,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil
    ) -> [ScoredOutfit] {
        guard !outfit.extras.contains(where: { $0.category == category }),
              SwapJudgment.clothesBlock(Self.live(outfit, in: closet), beside: [], asShown: outfit) == nil
        else { return [] }
        let asWorn = scoredAsWorn(outfit, context: context, coldCause: coldCause, standIn: standIn)
        let options = Finishing.options(category, for: outfit, from: closet, context: context)
        return options.prefix(limit.map { max($0, 0) } ?? options.count)
            .map { asWorn.wearing(Outfit(items: outfit.allItems + [$0])) }
    }

    /// An outfit whose extras were edited, scored as its clothes are and still marked when they aren't warm enough
    /// for the day, for the reason they were (`coldCause`; the closet's lack when none is known): extras change
    /// neither. Without it, a bag added to outfits too cold only with the piece asked for would turn the note into
    /// "nothing in your closet is warm enough". A stand-in stays one (`standIn`).
    internal func scoredAsWorn(
        _ outfit: Outfit,
        context: OutfitContext,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil
    ) -> ScoredOutfit {
        let isTooCold = Rules.violations(of: outfit, context: context).contains(.tooCold)
        return ScoredOutfit(
            outfit: outfit,
            breakdown: scorer.score(outfit, context: context),
            coldCause: isTooCold ? coldCause ?? .closet : nil,
            standIn: standIn
        )
    }
}
