import Foundation

/// The part of the outfit search that is about two tops: which pairs are tried, and how many.
extension OutfitGenerator {
    /// The pairs of tops to build outfits on, outer first: each shirt that opens with the tees that go under it on
    /// this day and occasion (`Layering.suits`). A top asked for keeps only the pairs it is in, over or under.
    ///
    /// A closet of two dozen tees and a dozen shirts makes hundreds of pairs, each a base to try with every pair of
    /// trousers, so a search with a beam keeps the `partnersPerOuter` tees that go best with each shirt and the best
    /// `mostPairs` in all. A search of a small pool with no beam (a packed bag) keeps every pair, in the order of
    /// their ids, up to `mostPairsUnpruned`.
    func layeredPairs(of tops: [Item], around must: Item?, context: OutfitContext, beam: Int?) -> [[Item]] {
        guard Layering.occasions.contains(context.occasion),
              must.map({ [.midLayer, .onePiece].contains($0.category) }) != true
        else { return [] }
        let asked = must?.category == .top ? must : nil
        let partners = { (outer: Item) in
            tops.lazy.filter { inner in
                (asked == nil || asked == outer || asked == inner)
                    && Layering.suits(outer: outer, inner: inner, context: context)
            }
        }
        let outers = tops.filter(\.opensAtFront)
        guard beam != nil else {
            // One at a time, so a pool with hundreds of pairs stops at the bound without building the rest.
            return Array(
                outers.lazy.flatMap { outer in partners(outer).map { [outer, $0] } }.prefix(Self.mostPairsUnpruned)
            )
        }
        let ranking = Self.ranking(on: context.date)
        return outers
            .flatMap { outer in
                partners(outer)
                    .map { Outfit(items: [outer, $0]) }
                    .map { ScoredOutfit(outfit: $0, breakdown: scorer.score($0, context: context, partial: true)) }
                    .sorted(by: ranking)
                    .prefix(Self.partnersPerOuter)
            }
            .sorted(by: ranking)
            .prefix(Self.mostPairs)
            .map(\.outfit.items)
    }

    /// How many tees are tried under each open shirt, and how many pairs of tops in all, in a search with a beam.
    static let partnersPerOuter = 2
    static let mostPairs = 12
    /// The most pairs a search with no beam builds on. A packed bag has a handful; the bound keeps a pool that
    /// happens to be large (a whole closet as the bag) from trying every tee under every shirt.
    static let mostPairsUnpruned = 60
    /// Outfits with two tops get half the beam outfits with one do.
    static let layeredBeamDivisor = 2
}
