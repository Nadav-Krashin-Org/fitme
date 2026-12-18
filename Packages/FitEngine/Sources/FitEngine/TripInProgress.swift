import Foundation

/// One outfit slot of a trip that's under way, as planned or as worn.
public struct TripSlot: Hashable, Sendable {
    public var dayIndex: Int
    public var occasion: Occasion
    /// What the slot wears: the planned outfit, or the one worn. Empty when nothing dresses it.
    public var items: [Item]
    public var isWorn: Bool

    public init(dayIndex: Int, occasion: Occasion, items: [Item], isWorn: Bool) {
        self.dayIndex = dayIndex
        self.occasion = occasion
        self.items = items
        self.isWorn = isWorn
    }
}

/// A slot and the outfit found for it.
public struct SlotChoice: Hashable, Sendable {
    /// The slot's index in the trip's slots.
    public let slot: Int
    public let outfit: ScoredOutfit
}

/// During a trip, the bag changes one slot at a time: a piece bought on the way is worn on the soonest day it suits,
/// and a piece left behind is replaced only where it was planned. The rest of the plan stays as it is: nothing here
/// replans the trip.
public extension PackingOptimizer {
    /// The soonest slot from day `today` on, not worn yet, that a good outfit from the bag with `piece` in it
    /// dresses. `slots` are in trip order, as the plan lists them. `startingAt` begins the search at that slot and
    /// comes back round to the ones before it, so "another day" can cycle through the slots that work.
    func soonestSlot(
        for piece: Item,
        in slots: [TripSlot],
        trip: [TripDay],
        bag: [Item],
        fromDay today: Int,
        startingAt start: Int = 0,
        profile: StyleProfile? = nil
    ) -> SlotChoice? {
        let open = slots.indices.filter { !slots[$0].isWorn && slots[$0].dayIndex >= today }
        for index in open.filter({ $0 >= start }) + open.filter({ $0 < start }) {
            if let outfit = outfit(
                forSlot: index,
                of: slots,
                trip: trip,
                bag: bag,
                including: piece,
                profile: profile
            ) {
                return SlotChoice(slot: index, outfit: outfit)
            }
        }
        return nil
    }

    /// The best good outfit from the bag for one slot (with `piece` in it, when given), finished with the bag's
    /// extras. Like the packer's: it scores at least `scoreThreshold`, wears the rain gear the bag has on a rainy
    /// day, and keeps the laundry limits given what the slot's other slots in its laundry cycle wear, worn or
    /// planned. Without a piece, when every good outfit breaks a limit, the one that breaks them least, as packing
    /// does (a top is repeated; the plan says so). A new piece is only offered within the limits: it shouldn't come
    /// with a repeated top. Nil when the bag has no good outfit for the slot. When nothing in the bag passes every
    /// rule, the closest it has (`OutfitGenerator.slotOutfits`).
    func outfit(
        forSlot index: Int,
        of slots: [TripSlot],
        trip: [TripDay],
        bag: [Item],
        including piece: Item? = nil,
        profile: StyleProfile? = nil
    ) -> ScoredOutfit? {
        guard let group = group(forSlot: index, of: slots, trip: trip, bag: bag, profile: profile) else { return nil }
        // A piece left out of the bag since it was offered (a repack) can't be worn.
        if let piece, !bag.contains(piece) {
            return nil
        }
        let context = group.context
        let extra = piece.flatMap { $0.category.isExtra ? $0 : nil }
        let clothing = extra == nil ? piece : nil
        // A piece that's never worn (sunglasses, a tie) has no outfit to go in.
        if let clothing, !clothing.category.isCore {
            return nil
        }
        let wears = wearsInCycle(around: index, of: slots, tripLength: trip.count)
        // What the slot itself needs decides whether the bag has a valid outfit for it: rain cover, the extra asked
        // for, and for a new piece the laundry limits. Only then is the closest the bag has looked for.
        let candidates = generator.slotOutfits(
            from: bag,
            context: context,
            mustInclude: clothing,
            minScore: options.scoreThreshold
        ) { outfit in
            group.accepts(outfit) && extra.map { Finishing.suits($0, outfit, context: context) } ?? true
                && (piece == nil || isWithinWearLimits(outfit, wears: wears))
        }
        let withinLimits = candidates.first { isWithinWearLimits($0.outfit, wears: wears) }
        let pick = piece == nil
            ? withinLimits ?? candidates.min { leastWorn($0, $1, wears: wears) }
            : withinLimits
        return pick.map { $0.wearing(Finishing.finish($0.outfit, from: bag, context: context, including: extra)) }
    }

    /// A slot that lost pieces when they were left out of the bag. When only extras went, it keeps its clothes and
    /// is finished again from the bag's extras: leaving a tote behind shouldn't change what's worn. Otherwise the
    /// best good outfit the bag has (`outfit(forSlot:)`). On a day nothing in the `closet` passes every rule for,
    /// the closest the bag has, as packing dresses such a day (`outfitsByGroup`): marked not warm enough when it
    /// isn't. When the closet could dress it, it's left bare, since the bag is short of something the owner has.
    /// Kept clothes aren't judged again: a day planned in the closest outfit keeps it when only an extra left, still
    /// marked not warm enough when it isn't (`scoredAsWorn`).
    func redressed(
        slot index: Int,
        of slots: [TripSlot],
        trip: [TripDay],
        bag: [Item],
        closet: [Item]? = nil,
        profile: StyleProfile? = nil
    ) -> ScoredOutfit? {
        guard let group = group(forSlot: index, of: slots, trip: trip, bag: bag, profile: profile) else { return nil }
        let clothes = Outfit(items: slots[index].items).items
        if !clothes.isEmpty, clothes.allSatisfy(bag.contains) {
            let kept = Outfit(items: clothes)
            return generator.scoredAsWorn(kept, context: group.context)
                .wearing(Finishing.finish(kept, from: bag, context: group.context))
        }
        let closetCanDress = closet.map { canDress(group, from: $0) } ?? false
        if let found = outfit(forSlot: index, of: slots, trip: trip, bag: bag, profile: profile) {
            // The closest the bag has stands only where planning would dress the day in it: nothing at home dresses
            // it either.
            let isValid = Rules.violations(of: Outfit(items: found.outfit.items), context: group.context).isEmpty
            return isValid || !closetCanDress ? found : nil
        }
        guard closet != nil, !closetCanDress else { return nil }
        let wears = wearsInCycle(around: index, of: slots, tripLength: trip.count)
        let warmest = generator.warmestFallback(
            from: bag,
            context: group.context,
            mustInclude: nil,
            beam: nil,
            minScore: options.scoreThreshold
        ) { group.accepts($0) }
        let pick = warmest.first { isWithinWearLimits($0.outfit, wears: wears) }
            ?? warmest.min { leastWorn($0, $1, wears: wears) }
        return pick.map { $0.wearing(Finishing.finish($0.outfit, from: bag, context: group.context)) }
    }

    /// Whether the closet at home could dress a slot the bag can't, as the packer decides it when it leaves a day
    /// undressed: then the bag is short of something the owner has, not the closet.
    func closetCouldDress(
        slot index: Int,
        of slots: [TripSlot],
        trip: [TripDay],
        bag: [Item],
        closet: [Item],
        profile: StyleProfile? = nil
    ) -> Bool {
        guard let group = group(forSlot: index, of: slots, trip: trip, bag: bag, profile: profile) else { return false }
        return canDress(group, from: closet, minScore: options.scoreThreshold)
    }

    /// How many distinct good outfits the bag makes across the trip, counted as packing counts them
    /// (`PackingResult.outfitCount`). During the trip it's counted again whenever the bag changes.
    func outfitCount(packed: [Item], trip: [TripDay], profile: StyleProfile? = nil, closet: [Item]? = nil) -> Int {
        let plan = TripPlan(trip: trip, laundryEveryNDays: options.laundryEveryNDays, profile: profile)
            .requiringRainGear(from: packed)
        return Self.distinctCount(outfitsByGroup(capsule: packed, plan: plan, closet: closet).outfits)
    }

    /// The slot as the packer sees it: dressed for its own day's weather, asking for the rain gear the bag has.
    private func group(
        forSlot index: Int,
        of slots: [TripSlot],
        trip: [TripDay],
        bag: [Item],
        profile: StyleProfile?
    ) -> TripPlan.Group? {
        guard slots.indices.contains(index), trip.indices.contains(slots[index].dayIndex) else { return nil }
        let slot = slots[index]
        let day = trip[slot.dayIndex]
        let alone = TripDay(date: day.date, weather: day.weather, occasions: [slot.occasion])
        return TripPlan(trip: [alone], laundryEveryNDays: nil, profile: profile)
            .requiringRainGear(from: bag)
            .groups.first
    }

    /// How often each piece is worn by the other slots in the same laundry cycle as slot `index`.
    private func wearsInCycle(around index: Int, of slots: [TripSlot], tripLength: Int) -> [String: Int] {
        let cycleLength = options.laundryEveryNDays ?? max(tripLength, 1)
        let cycle = slots[index].dayIndex / cycleLength
        var wears: [String: Int] = [:]
        for other in slots.indices where other != index && slots[other].dayIndex / cycleLength == cycle {
            for item in Outfit(items: slots[other].items).items {
                wears[item.id, default: 0] += 1
            }
        }
        return wears
    }
}
