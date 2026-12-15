import Foundation

/// Picks the capsule of items that covers every day of a trip with good outfits, using as little suitcase as possible.
///
/// Greedy marginal gain: repeatedly add the item that unlocks the most new good outfits for the slots that still
/// need them, per unit of packing cost. When no single item helps (e.g. a formal dinner needs new shoes *and* a
/// new outfit), a whole outfit is added at once. A final pass drops anything that turned out redundant.
///
/// "Covered" means every slot in a laundry cycle gets its own top or one-piece, and statement pieces aren't repeated
/// within a cycle; plain bottoms, shoes and layers repeat.
public struct PackingOptimizer: Sendable {
    public var generator: OutfitGenerator
    public var options: PackingOptions

    /// Safety stop for the greedy loop; real trips converge in well under this.
    private static let maxIterations = 100
    /// Gains below this are rounding noise, not real improvements.
    private static let gainEpsilon = 1e-9
    /// Score points an injected outfit earns per item it reuses from the capsule.
    private static let reuseBonus = 6.0
    /// Beam width when searching the whole closet for an outfit to inject.
    private static let injectionBeamWidth = 120

    public init(generator: OutfitGenerator = OutfitGenerator(), options: PackingOptions = PackingOptions()) {
        self.generator = generator
        self.options = options
    }

    public func pack(closet: [Item], trip: [TripDay], profile: StyleProfile? = nil) -> PackingResult {
        let stated = packed(closet: closet, trip: trip, profile: profile)
        // Taste chooses among outfits, and so among pieces: a pair of shoes taken for its color can use up the room
        // the trainers for another day needed. It must never cost a day its outfit, so when the bag leaves a day
        // undressed, the bag packed with nothing stated stands if it dresses more.
        guard var plain = profile, !plain.preferences.isEmpty, !stated.uncovered.isEmpty else { return stated }
        plain.preferences = plain.preferences.withoutStatedTaste
        let neutral = packed(closet: closet, trip: trip, profile: plain)
        return neutral.uncovered.count < stated.uncovered.count ? neutral : stated
    }

    private func packed(closet: [Item], trip: [TripDay], profile: StyleProfile?) -> PackingResult {
        let base = TripPlan(trip: trip, laundryEveryNDays: options.laundryEveryNDays, profile: profile)
        let candidates = closet
            .filter { item in base.groups.contains { Rules.isEligible(item, for: $0.context) } }
            .sorted { $0.id < $1.id }

        let brought = closet.filter { options.mustPack.contains($0.id) }.sorted { $0.id < $1.id }
        // The clothes are packed on their own, so a bag the user is bringing never takes a shirt's place under an
        // item limit; what isn't clothing joins the bag afterwards.
        let mustPack = brought.filter(\.category.isCore)

        // The bag is chosen without the layer points and the days are dressed from it with them. A coat chosen for
        // how one day's layer sits under it can use up the only coat warm enough for another day (a carry-on's one
        // coat), and a day dressed too cold still counts as dressed, so no retry would notice.
        let bagger = PackingOptimizer(generator: generator.withoutLayerPoints, options: options)
        // First aim for the rain gear the closet has; then plan with what made it into the bag (the limits may
        // keep some out) and keep packing for those days, so every slot still gets its own top.
        var capsule = bagger.grow(mustPack, plan: base.requiringRainGear(from: closet), candidates: candidates)
        let wearable = base.requiringRainGear(from: capsule)
        capsule = bagger.grow(capsule, plan: wearable, candidates: candidates)
        capsule = bagger.pruned(capsule, plan: wearable)
        capsule = bagger.withWarmestForTheCold(capsule, plan: wearable, candidates: candidates)
        var clothed = assemble(capsule: capsule, trip: trip, plan: wearable, closet: candidates)
        clothed.items += brought.filter { !$0.category.isCore }
        return finished(clothed, trip: trip, profile: profile, choosingFrom: closet.filter(\.category.isExtra))
    }

    /// Days colder than anything in the closet: nothing in it makes them a valid outfit, so pack the warmest outfit
    /// that's right in every other way and fits the bag (it's marked as not warm enough when assigned). Days the
    /// closet could dress but the bag doesn't are left uncovered, not filled with a cold outfit.
    private func withWarmestForTheCold(_ capsule: [Item], plan: TripPlan, candidates: [Item]) -> [Item] {
        var packed = capsule
        for group in plan.groups {
            guard !canDress(group, from: packed), !canDress(group, from: candidates) else { continue }
            // The warmest of the outfits that fit: the warmest of all may need a jacket the bag has no room for.
            let warmest = generator.warmestFallback(
                from: candidates,
                context: group.context,
                mustInclude: nil,
                beam: generator.beamWidth
            ) { group.accepts($0) && fits($0.items.filter { !packed.contains($0) }, into: packed) }.first
            if let warmest {
                packed += warmest.outfit.items.filter { !packed.contains($0) }
            }
        }
        return packed
    }

    /// Whether `pool` makes a valid outfit for the group, warm enough, with any rain gear it needs, and scoring at
    /// least `minScore`.
    func canDress(_ group: TripPlan.Group, from pool: [Item], minScore: Double = 0) -> Bool {
        generator.build(from: pool, context: group.context, mustInclude: nil, beam: generator.beamWidth)
            .contains { $0.score >= minScore && group.accepts($0.outfit) }
    }

    /// Greedy marginal gain from `capsule` until every slot is covered or nothing more helps.
    private func grow(_ start: [Item], plan: TripPlan, candidates: [Item]) -> [Item] {
        var capsule = start
        var states = recompute(capsule: capsule, groups: plan.groups)
        var exhausted = Set<Int>()

        for _ in 0 ..< Self.maxIterations {
            let current = match(states, plan: plan)
            let deficient = current.unfilled.keys.filter { !exhausted.contains($0) }
            guard let neediest = deficient.max(by: { a, b in
                (current.unfilled[a, default: 0], b) < (current.unfilled[b, default: 0], a)
            }) else { break }

            if let step = bestSingleItem(candidates: candidates, capsule: capsule, states: states, plan: plan) {
                capsule.append(step.item)
                states = step.states
                continue
            }

            // Nothing helps alone: add a whole outfit for the neediest group, reusing what's packed.
            let usedBases = Set(states.flatMap { $0.values.map(\.outfit.baseKey) })
            if let outfit = injection(
                for: plan.groups[neediest],
                capsule: capsule,
                closet: candidates,
                usedBases: usedBases
            ) {
                capsule.append(contentsOf: outfit.outfit.items.filter { !capsule.contains($0) })
                states = recompute(capsule: capsule, groups: plan.groups)
            } else {
                exhausted.insert(neediest)
            }
        }
        return capsule
    }

    /// The day-by-day plan for a capsule chosen elsewhere, e.g. after the user added or removed items by hand. With
    /// the `closet`, a day the bag is too cold for but the closet could dress stays undressed, as when packing.
    public func plan(
        packed: [Item],
        trip: [TripDay],
        profile: StyleProfile? = nil,
        closet: [Item]? = nil
    ) -> PackingResult {
        let plan = TripPlan(trip: trip, laundryEveryNDays: options.laundryEveryNDays, profile: profile)
            .requiringRainGear(from: packed)
        let clothed = assemble(capsule: packed, trip: trip, plan: plan, closet: closet)
        return finished(clothed, trip: trip, profile: profile, choosingFrom: nil)
    }

    // MARK: Greedy step

    /// Per group: the best good outfit for each distinct base (top / one-piece).
    typealias GroupStates = [[String: ScoredOutfit]]

    private func bestSingleItem(
        candidates: [Item],
        capsule: [Item],
        states: GroupStates,
        plan: TripPlan
    ) -> (item: Item, states: GroupStates)? {
        let currentValue = match(states, plan: plan).value
        var best: (item: Item, states: GroupStates)?
        var bestRatio = 0.0

        for item in candidates where !capsule.contains(item) && fits([item], into: capsule) {
            var newStates = states
            for g in plan.groups.indices where Rules.isEligible(item, for: plan.groups[g].context) {
                let unlocked = generator.allOutfits(
                    from: capsule + [item],
                    context: plan.groups[g].context,
                    mustInclude: item,
                    minScore: options.scoreThreshold
                ).filter { plan.groups[g].accepts($0.outfit) }
                newStates[g] = merged(states[g], with: unlocked)
            }
            let gain = match(newStates, plan: plan).value - currentValue
            let ratio = gain / options.cost(of: item)
            if gain > Self.gainEpsilon, ratio > bestRatio {
                best = (item, newStates)
                bestRatio = ratio
            }
        }
        return best
    }

    private func injection(
        for group: TripPlan.Group,
        capsule: [Item],
        closet: [Item],
        usedBases: Set<String>
    ) -> ScoredOutfit? {
        let wide = OutfitGenerator(
            scorer: generator.scorer,
            beamWidth: max(generator.beamWidth, Self.injectionBeamWidth)
        )
        let reuseRank = { (outfit: ScoredOutfit) -> Double in
            outfit.rankScore + Self.reuseBonus * Double(outfit.outfit.items.filter(capsule.contains).count)
        }
        let usable = wide.build(from: closet, context: group.context, mustInclude: nil, beam: wide.beamWidth)
            .filter { $0.score >= options.scoreThreshold && !usedBases.contains($0.outfit.baseKey) }
            .filter { group.accepts($0.outfit) }
            .filter { fits($0.outfit.items.filter { !capsule.contains($0) }, into: capsule) }
        return Self.sparingTops(usable).max { (reuseRank($0), $1.id) < (reuseRank($1), $0.id) }
    }

    // MARK: Objective

    /// The outfit's pieces worn at most once per laundry cycle (`Item.isWornOncePerCycle`): both tops of a pair.
    static func oncePerCycle(_ outfit: Outfit) -> [String] {
        outfit.items.filter(\.isWornOncePerCycle).map(\.id).sorted()
    }

    /// Keeps the best outfit per once-per-cycle combination and bottom, so a base's version without a statement piece
    /// survives alongside the one with it, and so does its version with other trousers once one pair is worn out.
    private func merged(_ state: [String: ScoredOutfit], with outfits: [ScoredOutfit]) -> [String: ScoredOutfit] {
        var result = state
        for outfit in outfits {
            let key = (Self.oncePerCycle(outfit.outfit) + [outfit.outfit.bottom?.id ?? ""]).joined(separator: "|")
            if let current = result[key], !OutfitGenerator.ranking(outfit, current) {
                continue
            }
            result[key] = outfit
        }
        return result
    }

    /// Gives each slot its own base (and statement pieces) within a laundry cycle, scarcest groups first, wearing no
    /// bottom more often than the day plan allows. Coverage dominates (1 per filled slot); quality breaks ties (up to
    /// 0.5 more each).
    private func match(_ states: GroupStates, plan: TripPlan) -> (value: Double, unfilled: [Int: Int]) {
        var value = 0.0
        var unfilled: [Int: Int] = [:]
        for cycle in plan.cycles {
            var used = Set<String>()
            var bottomWears: [String: Int] = [:]
            let choices = states.map { Self.choices(among: Array($0.values)) }
            let scarcestFirst = cycle.sorted {
                (choices[plan.slots[$0].group], $0) < (choices[plan.slots[$1].group], $1)
            }
            for slotIndex in scarcestFirst {
                let group = plan.slots[slotIndex].group
                let fresh = states[group].values
                    .filter { used.isDisjoint(with: Self.oncePerCycle($0.outfit)) }
                    .filter {
                        $0.outfit.bottom.map { bottomWears[$0.id, default: 0] < options.maxWearsPerBottom } ?? true
                    }
                let pick = Self.sparingTops(fresh).max { OutfitGenerator.ranking($1, $0) }
                if let pick {
                    used.formUnion(Self.oncePerCycle(pick.outfit))
                    if let bottom = pick.outfit.bottom {
                        bottomWears[bottom.id, default: 0] += 1
                    }
                    value += 1 + 0.5 * pick.rankScore / 100
                } else {
                    unfilled[group, default: 0] += 1
                }
            }
        }
        return (value, unfilled)
    }

    private func recompute(capsule: [Item], groups: [TripPlan.Group]) -> GroupStates {
        groups.map { group in
            merged(
                [:],
                with: generator.allOutfits(from: capsule, context: group.context, minScore: options.scoreThreshold)
                    .filter { group.accepts($0.outfit) }
            )
        }
    }

    /// Whether `added` can go in the bag. Each limit is checked only for the categories being added, so pieces the
    /// user brings over a limit (four pairs of shoes) use up that category without blocking a top or trousers.
    private func fits(_ added: [Item], into capsule: [Item]) -> Bool {
        let bag = capsule + added
        if let maxItems = options.maxItems, bag.count > maxItems {
            return false
        }
        let limits: [ItemCategory: Int] = [.shoes: options.maxShoes, .outerwear: options.maxOuterwear]
        return limits.allSatisfy { category, limit in
            !added.contains { $0.category == category } || bag.count(where: { $0.category == category }) <= limit
        }
    }

    /// Drops items whose removal doesn't lower the objective, most expensive first. Pieces the user will bring stay.
    private func pruned(_ capsule: [Item], plan: TripPlan) -> [Item] {
        var current = capsule
        var currentValue = match(recompute(capsule: current, groups: plan.groups), plan: plan).value
        let optional = capsule.filter { !options.mustPack.contains($0.id) }
        for item in optional.sorted(by: { (options.cost(of: $0), $1.id) > (options.cost(of: $1), $0.id) }) {
            let without = current.filter { $0 != item }
            let value = match(recompute(capsule: without, groups: plan.groups), plan: plan).value
            if value >= currentValue - Self.gainEpsilon {
                current = without
                currentValue = value
            }
        }
        return current
    }

    // MARK: Day plan

    /// `closet`, when known, keeps the too-cold fallback to days nothing in it can dress: a day only the bag is too
    /// cold for (a warm coat left out by the jacket limit) is left undressed, not called colder than the closet.
    private func assemble(capsule: [Item], trip: [TripDay], plan: TripPlan, closet: [Item]?) -> PackingResult {
        let (outfitsByGroup, closetCouldDress) = outfitsByGroup(capsule: capsule, plan: plan, closet: closet)
        let baseCounts = outfitsByGroup.map { Set($0.map(\.outfit.baseKey)).count }
        var picks: [Int: (outfit: ScoredOutfit, overLimit: Bool)] = [:]

        for cycle in plan.cycles {
            var wears: [String: Int] = [:]
            let scarcestFirst = cycle.sorted {
                (baseCounts[plan.slots[$0].group], $0) < (baseCounts[plan.slots[$1].group], $1)
            }
            for slotIndex in scarcestFirst {
                let candidates = outfitsByGroup[plan.slots[slotIndex].group]
                let withinLimits = candidates.filter { isWithinWearLimits($0.outfit, wears: wears) }
                let pick = Self.sparingTops(withinLimits)
                    .max { (adjusted($0, wears), $1.id) < (adjusted($1, wears), $0.id) }
                    ?? candidates.min { leastWorn($0, $1, wears: wears) }
                guard let pick else { continue }
                for item in pick.outfit.items {
                    wears[item.id, default: 0] += 1
                }
                picks[slotIndex] = (pick, !withinLimits.contains(pick))
            }
        }

        let assignments = plan.slots.enumerated().map { index, slot in
            SlotAssignment(
                dayIndex: slot.dayIndex,
                date: trip[slot.dayIndex].date,
                occasion: slot.occasion,
                outfit: picks[index]?.outfit,
                exceedsWearLimit: picks[index]?.overLimit ?? false,
                closetCouldDress: picks[index] == nil && closetCouldDress.contains(slot.group)
            )
        }
        return PackingResult(
            items: capsule.sorted { ($0.category.layerOrder, $0.id) < ($1.category.layerOrder, $1.id) },
            assignments: assignments,
            outfitCount: Self.distinctCount(outfitsByGroup)
        )
    }

    /// The outfits the capsule makes for each group, and the groups it can't dress that the closet could.
    func outfitsByGroup(
        capsule: [Item],
        plan: TripPlan,
        closet: [Item]?
    ) -> (outfits: [[ScoredOutfit]], closetCouldDress: Set<Int>) {
        var closetCouldDress = Set<Int>()
        let outfits = plan.groups.enumerated().map { index, group in
            let outfits = generator.allOutfits(from: capsule, context: group.context, minScore: options.scoreThreshold)
                .filter { group.accepts($0.outfit) }
            guard outfits.isEmpty else { return outfits }
            if let closet {
                // As good as the bag must be: then the bag left something at home.
                if canDress(group, from: closet, minScore: options.scoreThreshold) {
                    closetCouldDress.insert(index)
                    return []
                }
                // Warm enough outfits exist, just none good enough: the closet lacks something, not warmth.
                if canDress(group, from: closet) {
                    return []
                }
            }
            // Colder than anything in the closet: dress the day in the warmest that's otherwise right, and say so.
            return generator.warmestFallback(from: capsule, context: group.context, mustInclude: nil, beam: nil) {
                group.accepts($0)
            }
        }
        return (outfits, closetCouldDress)
    }

    /// How many distinct outfits the groups have between them: the "outfits" a bag is said to make.
    static func distinctCount(_ outfitsByGroup: [[ScoredOutfit]]) -> Int {
        Set(outfitsByGroup.flatMap { $0.map(\.id) }).count
    }

    func isWithinWearLimits(_ outfit: Outfit, wears: [String: Int]) -> Bool {
        let fresh = Self.oncePerCycle(outfit).allSatisfy { wears[$0, default: 0] < 1 }
        let bottomOK = outfit.bottom.map { wears[$0.id, default: 0] < options.maxWearsPerBottom } ?? true
        return fresh && bottomOK
    }

    /// Repeating bottoms and shoes is fine, but spread the wear when there's a choice.
    private func adjusted(_ outfit: ScoredOutfit, _ wears: [String: Int]) -> Double {
        outfit.rankScore - 2 * Double(outfit.outfit.items.map { wears[$0.id, default: 0] }.reduce(0, +))
    }

    /// Fallback ordering when every option breaks a wear limit: least-worn base, then best score.
    func leastWorn(_ a: ScoredOutfit, _ b: ScoredOutfit, wears: [String: Int]) -> Bool {
        (wears[a.outfit.baseKey, default: 0], -a.rankScore, a.id)
            < (wears[b.outfit.baseKey, default: 0], -b.rankScore, b.id)
    }
}

extension PackingOptimizer {
    /// How many outfits a slot is chosen from (`sparingTops`): how scarce it is, for filling the scarcest first.
    /// Counted this way a slot is as scarce as before there were pairs: three tees that go under its one shirt
    /// would otherwise make it look easy to fill, and another slot would take the shirt first.
    static func choices(among outfits: [ScoredOutfit]) -> Int {
        sparingTops(outfits).count
    }

    /// The outfits that wear one top, when any does; all of them when each wears two. A tee under an open shirt is a
    /// second top the cycle can't wear again, and a bag is the fewest pieces that dress every day: picked whenever
    /// it scored best, a pair left a later day of a four-top bag without a fresh top. So a day is dressed in two
    /// tops only when nothing with one dresses it.
    static func sparingTops(_ outfits: [ScoredOutfit]) -> [ScoredOutfit] {
        let withOneTop = outfits.filter { $0.outfit.innerTop == nil }
        return withOneTop.isEmpty ? outfits : withOneTop
    }
}
