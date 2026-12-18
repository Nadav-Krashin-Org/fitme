import Foundation

/// Packing for the days only the closest outfits the closet has can dress (`OutfitGenerator.warmestFallback`).
extension PackingOptimizer {
    /// The bag, planning rainy days the closest outfits dress with the rain gear they'd wear; when that leaves
    /// more days undressed than planning without it, the bag planned without it.
    func packed(closet: [Item], trip: [TripDay], profile: StyleProfile?) -> PackingResult {
        let covered = packed(closet: closet, trip: trip, profile: profile, withClosestRainGear: true)
        guard !covered.uncovered.isEmpty else { return covered }
        let plain = packed(closet: closet, trip: trip, profile: profile, withClosestRainGear: false)
        return plain.uncovered.count < covered.uncovered.count ? plain : covered
    }

    /// Days nothing in the closet makes a valid outfit for: colder than anything in it, or with only light tops for
    /// its warm coat. Pack the closest outfit that fits the bag (`OutfitGenerator.warmestFallback`; one too cold is
    /// marked as not warm enough when assigned) for each such day, within the laundry limits given what the others
    /// in its cycle took (a fresh top, a bottom not worn past its limit) while the bag has room, as the days the
    /// closet dresses properly get. What is packed already is worn again before anything new is added. Days the
    /// closet could dress but the bag doesn't are left uncovered, not filled with a fallback.
    func withWarmestForTheCold(_ capsule: [Item], plan: TripPlan, candidates: [Item]) -> [Item] {
        var packed = capsule
        let closestOnly = Set(plan.groups.indices.filter { index in
            !canDress(plan.groups[index], from: packed) && !canDress(plan.groups[index], from: candidates)
        })
        for cycle in plan.cycles {
            // Starting from what the days the bag dresses properly would wear, as the plan picks them.
            var wears: [String: Int] = [:]
            for slot in cycle where !closestOnly.contains(plan.slots[slot].group) {
                let group = plan.groups[plan.slots[slot].group]
                let worn = generator.allOutfits(from: packed, context: group.context, minScore: options.scoreThreshold)
                    .first { group.accepts($0.outfit) && isWithinWearLimits($0.outfit, wears: wears) }
                for item in worn?.outfit.items ?? [] {
                    wears[item.id, default: 0] += 1
                }
            }
            for slot in cycle where closestOnly.contains(plan.slots[slot].group) {
                let group = plan.groups[plan.slots[slot].group]
                // The warmest of the outfits that fit: the warmest of all may need a jacket the bag has no room for.
                let fitting = generator.warmestFallback(
                    from: candidates,
                    context: group.context,
                    mustInclude: nil,
                    beam: generator.beamWidth,
                    minScore: options.scoreThreshold,
                    keepingTheWarmestFew: true
                ) { outfit in
                    group.accepts(outfit) && isWithinWearLimits(outfit, wears: wears)
                        && fits(outfit.items.filter { !packed.contains($0) }, into: packed)
                }
                guard let pick = fitting.first(where: { $0.outfit.items.allSatisfy(packed.contains) })
                    ?? fitting.first
                else { continue }
                packed += pick.outfit.items.filter { !packed.contains($0) }
                for item in pick.outfit.items {
                    wears[item.id, default: 0] += 1
                }
            }
        }
        return packed
    }

    /// The rain gear (a waterproof coat, dry shoes) the closest outfits the closet has would wear on the rainy days
    /// of `plan` (which requires the closet's rain gear) that nothing valid in the closet dresses with it: only an
    /// outfit whose new pieces fit `capsule`'s limits counts, so gear that can't be packed never leaves a day bare.
    func rainGear(plan: TripPlan, candidates: [Item], fitting capsule: [Item]) -> [Item] {
        plan.groups.filter { ($0.needsRainJacket || $0.needsDryShoes) && !canDress($0, from: candidates) }
            .flatMap { group -> [Item] in
                let closest = generator.warmestFallback(
                    from: candidates,
                    context: group.context,
                    mustInclude: nil,
                    beam: generator.beamWidth,
                    minScore: options.scoreThreshold
                ) { group.accepts($0) && fits($0.items.filter { !capsule.contains($0) }, into: capsule) }.first
                return [closest?.outfit.outerwear, closest?.outfit.shoes].compactMap(\.self).filter(\.waterResistant)
            }
    }
}
