import Foundation

/// The part of the outfit search that is about two tops: which pairs are tried, and how many.
extension OutfitGenerator {
    /// The pairs of tops of one kind to build outfits on, outer first: each top that can be worn over another that
    /// way, with the tees that go under it on this day and occasion (`Layering.suits`). A top asked for keeps only
    /// the pairs it is in, over or under; under a jacket asked for, only the pairs that suit the day with it on.
    ///
    /// A closet of two dozen tees and a dozen shirts makes hundreds of pairs, each a base to try with every pair of
    /// trousers, so a search with a beam keeps the `partnersPerOuter` tees that go best with each shirt and the best
    /// `mostPairs` in all. A search of a small pool with no beam (a packed bag) keeps every pair, in the order of
    /// their ids, up to `mostPairsUnpruned`.
    ///
    /// Each kind is searched apart, on a budget of its own (`budget(for:)`), so a closet's dozen open shirts and
    /// its two henleys don't compete for the same few places.
    func layeredPairs(
        _ kind: Layering.Kind,
        of tops: [Item],
        around must: Item?,
        context: OutfitContext,
        beam: Int?
    ) -> [[Item]] {
        guard kind.occasions.contains(context.occasion),
              must.map({ [.midLayer, .onePiece].contains($0.category) }) != true
        else { return [] }
        let asked = must?.category == .top ? must : nil
        let jacket = must?.category == .outerwear ? must : nil
        let budget = Self.budget(for: kind)
        // Only tops that can go over another this way are tried against every other top: a closet of tees and
        // one henley asks about the henley's partners, not about every tee over every tee.
        let outers = tops.filter { Layering.canBeOuter($0, of: kind) }
        let partners = { (outer: Item) in
            tops.lazy.filter { inner in
                (asked == nil || asked == outer || asked == inner)
                    && Layering.suits(outer: outer, inner: inner, context: context, under: jacket)
            }
        }
        guard beam != nil else {
            // One at a time, so a pool with hundreds of pairs stops at the bound without building the rest.
            return Array(
                outers.lazy.flatMap { outer in partners(outer).map { [outer, $0] } }.prefix(budget.mostPairsUnpruned)
            )
        }
        let ranking = Self.ranking(on: context.date)
        return outers
            .flatMap { outer in
                partners(outer)
                    .map { Outfit(items: [outer, $0]) }
                    .map { ScoredOutfit(outfit: $0, breakdown: scorer.score($0, context: context, partial: true)) }
                    .sorted(by: ranking)
                    .prefix(budget.partnersPerOuter)
            }
            .sorted(by: ranking)
            .prefix(budget.mostPairs)
            .map(\.outfit.items)
    }

    /// How much of a search goes to one kind of two tops.
    struct PairBudget {
        /// How many tees are tried under each top worn over one, in a search with a beam.
        let partnersPerOuter: Int
        /// How many pairs of tops in all, in a search with a beam.
        let mostPairs: Int
        /// The most pairs a search with no beam builds on. A packed bag has a handful; the bound keeps a pool that
        /// happens to be large (a whole closet as the bag) from trying every tee under every shirt.
        let mostPairsUnpruned: Int
        /// The part of the beam its outfits get: half of what outfits with one top do, or a quarter.
        let beamDivisor: Int
    }

    /// An open shirt over a tee is Nadav's usual, and keeps the budget it had when it was the only kind. A tee
    /// under a pulled-on long sleeve is the rarer one, of fewer pieces (his closet has two henleys and a dozen
    /// shirts that open): a third of the pairs, which is two tees under each of two henleys, and half the open
    /// shirt's share of the beam.
    static func budget(for kind: Layering.Kind) -> PairBudget {
        switch kind {
        case .openShirt: PairBudget(partnersPerOuter: 2, mostPairs: 12, mostPairsUnpruned: 60, beamDivisor: 2)
        case .pulledOn: PairBudget(partnersPerOuter: 2, mostPairs: 4, mostPairsUnpruned: 20, beamDivisor: 4)
        }
    }
}
