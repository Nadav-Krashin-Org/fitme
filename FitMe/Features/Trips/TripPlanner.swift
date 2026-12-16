import FitEngine
import Foundation

/// Connects a trip's plan to `FitEngine`: packs a capsule, replans after edits, and finds swaps. The packing math is
/// slow enough (a second or two for a big closet) that it runs off the main actor.
struct TripPlanner: Sendable {
    var generator = OutfitGenerator()
    /// How many alternatives a swap offers.
    static let swapLimit = 6

    /// Packs the fewest pieces that dress every day around the ones the user will bring, and plans each day's
    /// outfits.
    @concurrent
    func pack(
        _ details: TripDetails,
        closet: [Item],
        profile: StyleProfile,
        packedUnworn: [String: Int] = [:]
    ) async -> TripDetails {
        var options = options(for: details)
        options.packedUnworn = packedUnworn
        options.mustPack = details.mustPackItemIDs
        let result = PackingOptimizer(generator: generator, options: options)
            .pack(closet: Self.packable(closet), trip: Self.engineDays(details), profile: profile)
        return Self.applying(result, to: details)
    }

    /// Replans every day from `packedIDs`, e.g. after the user added or left out an item. Outfits already worn stay.
    @concurrent
    func replan(
        _ details: TripDetails,
        packedIDs: [String],
        closet: [Item],
        profile: StyleProfile
    ) async -> TripDetails {
        let ids = Set(packedIDs)
        let packable = Self.packable(closet)
        let packed = packable.filter { ids.contains($0.id) }
        let result = PackingOptimizer(generator: generator, options: options(for: details))
            .plan(packed: packed, trip: Self.engineDays(details), profile: profile, closet: packable)
        return Self.applying(result, to: details)
    }

    /// Other outfits from the bag for one planned slot, best first.
    func alternatives(
        to planned: PlannedOutfit,
        in details: TripDetails,
        closet: [Item],
        profile: StyleProfile
    ) -> [ScoredOutfit] {
        guard let day = details.days[safe: planned.dayIndex] else { return [] }
        let ids = Set(details.packedItemIDs)
        let packed = Self.packable(closet).filter { ids.contains($0.id) }
        let context = OutfitContext(
            occasion: planned.occasion,
            weather: day.weather.dressFor,
            date: day.date,
            profile: profile
        )
        // In the plan's order, not the bag's: of two tops it says which is worn over the other, and an outfit with
        // them the other way round is another outfit, which would be offered as an alternative to itself.
        let packedByID = Dictionary(packed.map { ($0.id, $0) }) { first, _ in first }
        guard let current = Outfit(orderedIDs: planned.itemIDs, item: { packedByID[$0] }) else { return [] }
        return generator.alternatives(to: current, from: packed, context: context, limit: Self.swapLimit)
    }

    /// A planned outfit as the engine sees it, scored for its day.
    static func scored(
        _ planned: PlannedOutfit,
        in details: TripDetails,
        itemsByID: [String: Item],
        profile: StyleProfile? = nil
    ) -> ScoredOutfit? {
        // Its clothes may have been deleted since; a bag alone isn't an outfit.
        guard let outfit = Outfit(orderedIDs: planned.itemIDs, item: { itemsByID[$0] }), !outfit.items.isEmpty,
              let context = context(for: planned, in: details, profile: profile)
        else { return nil }
        return ScoredOutfit(outfit: outfit, breakdown: OutfitScorer().score(outfit, context: context))
    }

    /// The day and occasion a planned outfit is for, as the plan dressed it: the middle of the day's range.
    static func context(for planned: PlannedOutfit, in details: TripDetails, profile: StyleProfile?) -> OutfitContext? {
        details.days[safe: planned.dayIndex].map { day in
            OutfitContext(occasion: planned.occasion, weather: day.weather.dressFor, date: day.date, profile: profile)
        }
    }

    /// Per item: how many finished trips it was packed for and never worn.
    static func packedUnworn(from trips: [TripDetails]) -> [String: Int] {
        trips.flatMap(\.packedUnwornItemIDs).reduce(into: [:]) { counts, id in counts[id, default: 0] += 1 }
    }

    // MARK: Engine input

    func options(for details: TripDetails) -> PackingOptions {
        var options = details.luggage == .carryOn ? PackingOptions.carryOn : PackingOptions()
        options.laundryEveryNDays = details.laundry.everyNDays
        return options
    }

    static func engineDays(_ details: TripDetails) -> [TripDay] {
        details.days.map { TripDay(date: $0.date, weather: $0.weather.dressFor, occasions: $0.occasions) }
    }

    /// Everything can be packed: what's in the wash today will be clean by the trip.
    static func packable(_ closet: [Item]) -> [Item] {
        closet.map { item in
            var item = item
            item.isAvailable = true
            return item
        }
    }

    static func applying(_ result: PackingResult, to details: TripDetails) -> TripDetails {
        var updated = details
        updated.packedItemIDs = result.items.map(\.id)
        updated.outfitCount = result.outfitCount
        updated.outfits = result.assignments.map { assignment in
            let worn = details.outfits.first {
                $0.dayIndex == assignment.dayIndex && $0.occasion == assignment.occasion && $0.wornOn != nil
            }
            return worn ?? PlannedOutfit(
                dayIndex: assignment.dayIndex,
                occasion: assignment.occasion,
                itemIDs: assignment.outfit?.outfit.allItems.map(\.id) ?? [],
                isTooCold: assignment.outfit?.isWarmEnough == false,
                needsUnpackedPieces: assignment.closetCouldDress
            )
        }
        updated = markingRepeats(in: updated, items: result.items)
        // Keep ticks for what's still packed; essentials are ticked by name and always stay.
        let packed = Set(updated.packedItemIDs)
        let essentials = Set(Essentials.checklist(for: updated).map(\.name))
        updated.checkedOff = details.checkedOff.filter { packed.contains($0) || essentials.contains($0) }
        updated.wearSoon = details.wearSoon.filter(packed.contains)
        return updated
    }
}

extension TripPlanner {
    /// Flags outfits that wear a piece already worn earlier in the same laundry cycle that the engine keeps to one
    /// wear (`Item.isWornOncePerCycle`), walking the days in order.
    static func markingRepeats(in details: TripDetails, items: [Item]) -> TripDetails {
        let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
        var updated = details
        for (index, again) in zip(updated.outfits.indices, wornAgain(in: details, itemsByID: byID)) {
            updated.outfits[index].repeatsAPiece = !again.isEmpty
        }
        return updated
    }

    /// For each outfit of the trip, in the trip's order: its pieces kept to one wear between washes that an earlier
    /// day of the same laundry cycle already wore.
    private static func wornAgain(in details: TripDetails, itemsByID: [String: Item]) -> [Set<String>] {
        let cycleLength = details.laundry.everyNDays ?? max(details.days.count, 1)
        var again = [Set<String>](repeating: [], count: details.outfits.count)
        var usedByCycle: [Int: Set<String>] = [:]
        for index in details.outfits.indices
            .sorted(by: { details.outfits[$0].dayIndex < details.outfits[$1].dayIndex }) {
            let cycle = details.outfits[index].dayIndex / cycleLength
            let oncePerCycle = details.outfits[index].itemIDs.filter { itemsByID[$0]?.isWornOncePerCycle == true }
            again[index] = usedByCycle[cycle, default: []].intersection(oncePerCycle)
            usedByCycle[cycle, default: []].formUnion(oncePerCycle)
        }
        return again
    }

    /// What a repeated outfit wears again, in the trip's words and ready to follow "repeats": "a top", "trousers".
    /// The piece that is worn again, which isn't always the top: statement trousers, or a jacket with a print across
    /// its back, are kept to one wear too, and the outfit that repeats them may have a fresh top on. When several
    /// are, the one the outfit is built on (the dress or the top) is named.
    static func repeatedPiece(in planned: PlannedOutfit, of details: TripDetails, itemsByID: [String: Item]) -> String {
        let again = details.outfits.firstIndex(of: planned)
            .map { wornAgain(in: details, itemsByID: itemsByID)[$0] } ?? []
        // A plan marked before the closet changed may have no piece to name: the outfit's own, as it always said.
        let pieces = again.isEmpty ? Set(planned.itemIDs) : again
        let kinds: [ItemCategory] = [.onePiece, .top, .bottom, .midLayer, .outerwear, .shoes]
        let named = kinds.lazy.compactMap { kind in
            planned.itemIDs.lazy.compactMap { itemsByID[$0] }.first { pieces.contains($0.id) && $0.category == kind }
        }.first
        return switch named?.category {
        case .onePiece: "a dress"
        case .bottom: named?.isSkirt == true ? "a skirt" : "trousers"
        case .midLayer: "a layer"
        case .outerwear: "a jacket"
        case .shoes: "shoes"
        default: "a top"
        }
    }

    /// The trip's line about outfits that repeat a piece before the wash, or nil when none do.
    static func repeatsNote(for details: TripDetails, itemsByID: [String: Item]) -> String? {
        let repeating = details.outfits.filter(\.repeatsAPiece)
        guard !repeating.isEmpty else { return nil }
        // "a top", "a dress", "a top or a dress", "a top or trousers".
        let said = Set(repeating.map { repeatedPiece(in: $0, of: details, itemsByID: itemsByID) })
        let pieces = ["a top", "a dress", "a skirt", "trousers", "a layer", "a jacket", "shoes"].filter(said.contains)
        let piece = pieces.joined(separator: " or ")
        // Trousers and shoes are "they".
        let washed = pieces.contains { !$0.hasPrefix("a ") } ? "they're" : "it's"
        let count = repeating.count
        return "\(count) outfit\(count == 1 ? "" : "s") repeat\(count == 1 ? "s" : "") \(piece) before \(washed) "
            + "washed. Add \(piece), or plan laundry."
    }
}

extension Essentials {
    static func checklist(for details: TripDetails) -> [EssentialItem] {
        checklist(
            days: details.days.count,
            laundryEveryNDays: details.laundry.everyNDays,
            occasions: Set(details.days.flatMap(\.occasions))
        )
    }
}
