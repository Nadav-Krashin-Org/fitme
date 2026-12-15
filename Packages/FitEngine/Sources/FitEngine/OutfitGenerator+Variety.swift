import Foundation

/// Which of the ranked outfits a list shows, so it doesn't show the same few pieces over and over.
extension OutfitGenerator {
    /// Greedy max-marginal-relevance: trade a little score for outfits that don't repeat the same pieces,
    /// and especially not the same top. No pair of shoes appears more than `maxPerShoes` times while other shoes do
    /// nearly as well (within `shoeCapMargin` points) and are as right for the day (kit, weather, and how well the
    /// shoes suit the outfit), so a screen shows the shoes that work rather than one pair five times. A cap rather than
    /// a penalty: it changes nothing until one pair would take most of the screen, and it never trades running shoes on
    /// a run, boots on a freezing day, waterproof shoes in rain or black oxfords at a formal event for variety.
    /// Outfits in `avoiding` count as already chosen but aren't returned.
    ///
    /// Two outfits that can't be shown side by side (`cannotBeShown`) never are: once one is chosen the other is
    /// out of the running, so the next best takes its place and the list is shorter only when nothing else is left.
    /// On a tie a tee over a long sleeve goes after the others (`withShortOverLongAfterItsTies`).
    ///
    /// `level` sorts outfits into levels chosen from lowest first, in `ranked` order: everything above applies
    /// within a level, and an outfit is never chosen before one of a lower level. Other shoes for the cap are looked
    /// for in the same level; what is already chosen counts whatever its level. The closest outfits to an occasion
    /// asked for (`chosen`) are levelled by how close they come; elsewhere every outfit is on one level.
    static func diversified(
        _ ranked: [ScoredOutfit],
        limit: Int,
        avoiding: [Outfit] = [],
        overlapPenalty: Double = 12,
        sameBasePenalty: Double = 15,
        maxPerShoes: Int = 3,
        shoeCapMargin: Double = 4,
        level: (Outfit) -> Int = { _ in 0 }
    ) -> [ScoredOutfit] {
        var chosen: [ScoredOutfit] = []
        var taken = avoiding
        var remaining = withShortOverLongAfterItsTies(ranked, level: level).filter { candidate in
            !avoiding.contains { cannotBeShown(candidate.outfit, beside: $0, countingTheAllowance: false) }
        }
        while chosen.count < limit, !remaining.isEmpty {
            let shown = Dictionary(grouping: taken.compactMap(\.shoes), by: \.self).mapValues(\.count)
            let levels = remaining.map { level($0.outfit) }
            let values = remaining.map { candidate in
                let overlap = taken.map { jaccard(candidate.outfit, $0) }.max() ?? 0
                let repeatsBase = taken.contains { $0.baseKey == candidate.outfit.baseKey }
                return candidate.rankScore - overlapPenalty * overlap - (repeatsBase ? sameBasePenalty : 0)
            }
            guard let lowest = levels.min(),
                  let best = values.indices.filter({ levels[$0] == lowest }).max(by: { values[$0] < values[$1] })
            else { break }
            let top = remaining[best].breakdown
            let isCapped = remaining[best].outfit.shoes.map { shown[$0, default: 0] >= maxPerShoes } ?? false
            let otherShoes = values.indices.filter { i in
                let other = remaining[i]
                return levels[i] == lowest && other.outfit.shoes != remaining[best].outfit.shoes
                    && other.outfit.shoes.map { shown[$0, default: 0] < maxPerShoes } ?? true
                    && values[i] >= values[best] - shoeCapMargin
                    && other.breakdown.kit >= top.kit && other.breakdown.weather >= top.weather - 0.05
                    && other.breakdown.shoes >= top.shoes - 0.1
            }
            let index = isCapped ? otherShoes.max { values[$0] < values[$1] } ?? best : best
            let pick = remaining.remove(at: index)
            chosen.append(pick)
            taken.append(pick.outfit)
            remaining.removeAll { cannotBeShown($0.outfit, beside: pick.outfit) }
        }
        return chosen
    }
}
