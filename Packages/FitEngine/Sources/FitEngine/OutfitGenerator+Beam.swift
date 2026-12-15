import Foundation

/// The beam of the outfit search: which partial outfits go on to the next step.
extension OutfitGenerator {
    /// The partial outfits the rules allow so far, cut to the best `beam` (all of them when there is none).
    /// `withinBeam` keeps the cut at exactly that many; without it a few more are kept for each pair of shoes.
    /// `closeness` ranks them by how close they can come to an occasion asked for instead of by their score.
    func prune(
        _ partials: [[Item]],
        context: OutfitContext,
        beam: Int?,
        withinBeam: Bool = false,
        closeTo closeness: Closeness? = nil,
        keeping: (Outfit) -> Bool
    ) -> [[Item]] {
        let allowed = partials
            .map(Outfit.init(items:))
            .filter { Rules.violations(of: $0, context: context, partial: true).isEmpty && keeping($0) }
        // With no beam every partial outfit goes on, and the finished ones are ordered at the end: scoring them
        // here would only cost time, and packing searches this way thousands of times.
        guard let beam else { return allowed.map(\.items) }
        let scored = closeness?.ordered(allowed, scorer: scorer) ?? allowed
            .map { ScoredOutfit(outfit: $0, breakdown: scorer.score($0, context: context, partial: true)) }
            .sorted(by: Self.ranking(on: context.date))
        // The best few for every pair of shoes survive too: otherwise one pair that suits everything (white sneakers)
        // fills the whole beam, and nothing later can offer other shoes.
        var kept = Array(scored.prefix(beam))
        var perShoes = Dictionary(grouping: kept.compactMap(\.outfit.shoes), by: \.self).mapValues(\.count)
        for candidate in scored.dropFirst(beam) {
            guard let shoes = candidate.outfit.shoes, perShoes[shoes, default: 0] < Self.keptPerShoes else { continue }
            if withinBeam {
                // The search for two tops has a budget of its own, so the other shoes take the place of the
                // lowest of a pair that has more than its few, and the beam stays its size.
                guard let crowded = kept.lastIndex(where: { other in
                    other.outfit.shoes.map { perShoes[$0, default: 0] > Self.keptPerShoes } ?? false
                }) else { break }
                if let dropped = kept.remove(at: crowded).outfit.shoes {
                    perShoes[dropped, default: 0] -= 1
                }
            }
            kept.append(candidate)
            perShoes[shoes, default: 0] += 1
        }
        return kept.map(\.outfit.items)
    }
}
