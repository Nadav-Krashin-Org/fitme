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
        // A day the kind isn't worn on is known before any top is looked at: every tee in the closet can go over
        // a long sleeve, and on a mild day none of them is asked about.
        guard kind.occasions.contains(context.occasion), kind.isWornInTheCool(of: context.dressingWeather),
              must.map({ [.midLayer, .onePiece].contains($0.category) }) != true
        else { return [] }
        let asked = must?.category == .top ? must : nil
        let jacket = must?.category == .outerwear ? must : nil
        let budget = Self.budget(for: kind)
        // Only tops that can go over another this way are tried against every other top: a closet of tees and
        // one henley asks about the henley's partners, not about every tee over every tee.
        // A top whose back the dress code leaves out can't be the one that's seen (`isLeftOutForItsBack`): left
        // out here, before the few pairs are chosen, or its pairs take the places of ones that can be worn.
        let outers = tops.filter {
            Layering.canBeOuter($0, of: kind) && !Rules.isLeftOutForItsBack($0, context: context)
        }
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
    /// shirt's share of the beam. A tee over a long sleeve is worn "sometimes", and one at most is shown
    /// (`cannotBeShown`): the same small budget, though a closet has many tees that could go over.
    static func budget(for kind: Layering.Kind) -> PairBudget {
        switch kind {
        case .openShirt: PairBudget(partnersPerOuter: 2, mostPairs: 12, mostPairsUnpruned: 60, beamDivisor: 2)
        case .pulledOn, .shortOverLong:
            PairBudget(partnersPerOuter: 2, mostPairs: 4, mostPairsUnpruned: 20, beamDivisor: 4)
        }
    }

    /// A ranked list in the order a shown list is chosen from: where outfits rank the same, a tee over a long
    /// sleeve goes after the others, each group in the order it came. Nadav called it an option "sometimes", so
    /// it comes first only when it scores strictly best: the day's shuffle of ties gave it the top of Today as
    /// often as a henley with a jacket that scored the same 100. The search's own order (`ranking`) is left
    /// alone: packing reads it, and must give the same bag. Outfits tie only on the same `level` (`diversified`).
    static func withShortOverLongAfterItsTies(
        _ ranked: [ScoredOutfit],
        level: (Outfit) -> Int = { _ in 0 }
    ) -> [ScoredOutfit] {
        var ordered: [ScoredOutfit] = []
        var held: [ScoredOutfit] = []
        for candidate in ranked {
            if let waiting = held.first,
               waiting.rankScore != candidate.rankScore || level(waiting.outfit) != level(candidate.outfit) {
                ordered += held
                held = []
            }
            if candidate.outfit.layering == .shortOverLong {
                held.append(candidate)
            } else {
                ordered.append(candidate)
            }
        }
        return ordered + held
    }

    /// Whether `candidate` is left out of a list that shows `shown`. Two things are never shown side by side:
    /// - the same two tops both ways round (a henley over a tee, and that tee over the henley), whatever the
    ///   trousers, shoes or jacket: one list offers the two one way;
    /// - two outfits of a tee over a long sleeve, when `countingTheAllowance`. Nadav called it an option
    ///   "sometimes": one in a list is the option, two are a theme. A trip day's own outfit, beside which its
    ///   alternatives are shown, doesn't count: it is what is being replaced.
    public static func cannotBeShown(
        _ candidate: Outfit,
        beside shown: Outfit,
        countingTheAllowance: Bool = true
    ) -> Bool {
        guard let outer = candidate.top, let inner = candidate.innerTop, shown.innerTop != nil else { return false }
        if outer == shown.innerTop, inner == shown.top {
            return true
        }
        return countingTheAllowance && candidate.layering == .shortOverLong && shown.layering == .shortOverLong
    }
}
