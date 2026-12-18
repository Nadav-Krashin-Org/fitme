import Foundation
import Testing
@testable import FitEngine

/// The pairing rule of `TooLightUnderCoatTests` when packing and during a trip: days only the closest outfit dresses
/// (`PackingOptimizer.withWarmestForTheCold`), their rain gear, fresh tops, and slots changed on the way.
struct TooLightUnderCoatPackingTests {
    typealias Worn = LayeredCloset
    typealias Light = TooLightUnderCoatTests

    private let generator = OutfitGenerator()

    /// A trip of cold days with only light tops and the padded coat: every day is dressed, warm enough, in the coat.
    @Test func aTripOfColdDaysWithOnlyLightTopsIsCovered() {
        let closet = [Light.campShirt, Worn.whiteTee, Light.breton, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(3, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: closet, trip: trip)
        #expect(result.uncovered.isEmpty, "\(result.summary)")
        #expect(result.items.contains(Light.paddedCoat))
        for assignment in result.assignments {
            #expect(assignment.outfit?.outfit.outerwear == Light.paddedCoat)
            #expect(assignment.outfit?.isWarmEnough == true)
        }
    }

    /// The closest outfit packed for a day only stands as any packed outfit does: when it scores the bag's
    /// threshold. Set above it, the day is left undressed, as a warm enough outfit that scores too low leaves it,
    /// and so is a day redressed during the trip.
    @Test func theClosestOutfitMustScoreTheThreshold() {
        let closet = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        #expect(PackingOptimizer().pack(closet: closet, trip: trip).uncovered.isEmpty)
        var options = PackingOptions()
        options.scoreThreshold = 101
        let strict = PackingOptimizer(options: options)
        let packed = strict.pack(closet: closet, trip: trip)
        #expect(packed.assignments.allSatisfy { $0.outfit == nil }, "\(packed.summary)")
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: [], isWorn: false)]
        #expect(strict.redressed(slot: 0, of: slots, trip: trip, bag: closet, closet: closet) == nil)
    }

    /// A bag of light tops and the padded coat for a 9° trip, dressed in the closest it has: the day's other top can
    /// still be chosen, as an alternative and as the day's outfit during the trip.
    @Test func aTripDayInTheClosestOutfitHasAlternatives() throws {
        let bag = [Light.campShirt, Worn.whiteTee, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let day = Worn.day(.casual, 9)
        let planned = Light.clothes(Light.campShirt, Light.paddedCoat)
        let others = generator.alternatives(to: planned, from: bag, context: day)
        #expect(others.contains { $0.outfit.top == Worn.whiteTee && $0.isWarmEnough }, "\(others.map(\.id))")
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: [], isWorn: false)]
        let dressed = try #require(PackingOptimizer().outfit(forSlot: 0, of: slots, trip: trip, bag: bag))
        #expect(dressed.outfit.outerwear == Light.paddedCoat && dressed.isWarmEnough)
    }

    /// A day planned too cold for the closet's lack keeps saying so when it only loses its bag.
    @Test func aColdPlannedDayThatLostOnlyAnExtraIsStillTooCold() throws {
        let tote = makeItem("Black tote", .bag, ["#1A1A1A"])
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 3), occasions: [.casual])
        let planned = [Worn.whiteTee, Worn.jeans, Worn.sneakers, Light.paddedCoat, tote]
        let bag = planned.filter { $0 != tote }
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: planned, isWorn: false)]
        let redressed = try #require(PackingOptimizer().redressed(slot: 0, of: slots, trip: trip, bag: bag))
        #expect(redressed.outfit.items == Outfit(items: bag).items)
        #expect(redressed.coldCause == .closet)
    }

    /// A rainy 9° day whose bag has a fleece over the breton, valid but dry, and a padded coat that keeps rain out:
    /// over the fleece it is too warm, so during the trip the day is dressed in the breton under it, the closest the
    /// bag has, rather than nothing.
    @Test func aRainyTripDayFallsBackWhenItsValidOutfitsLackRainCover() throws {
        var coat = Light.paddedCoat
        coat.waterResistant = true
        let fleece = Worn.piece("Grey fleece", .midLayer, "#8E8E8E", warmth: 4)
        let bag = [Light.breton, fleece, Worn.jeans, Worn.sneakers, coat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9, precipitationChance: 0.8), occasions: [.casual])
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: [], isWorn: false)]
        let dressed = try #require(PackingOptimizer().outfit(forSlot: 0, of: slots, trip: trip, bag: bag))
        #expect(dressed.outfit.outerwear == coat && dressed.outfit.top == Light.breton)
    }

    /// A 9° day that lost its flannel, still at home: the closet could dress the day, so the bag's tee under the
    /// padded coat isn't accepted, as planning with this bag and closet leaves the day undressed.
    @Test func aDayTheClosetCouldDressIsNotRedressedInTheClosest() {
        let bag = [Worn.whiteTee, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let planned = [Light.flannel, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: planned, isWorn: false)]
        let optimizer = PackingOptimizer()
        #expect(optimizer.redressed(slot: 0, of: slots, trip: trip, bag: bag, closet: bag + [Light.flannel]) == nil)
        #expect(optimizer.redressed(slot: 0, of: slots, trip: trip, bag: bag, closet: bag) != nil)
    }

    /// Three 9° days in one laundry cycle, dressed in the closest the closet has: with room in the bag, each day
    /// gets a fresh top, as days the closet dresses properly do.
    @Test func closestOutfitDaysEachGetAFreshTop() {
        let closet = [Light.campShirt, Worn.whiteTee, Light.breton, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(3, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: closet, trip: trip)
        let tops = result.assignments.compactMap { $0.outfit?.outfit.top }
        #expect(tops.count == 3, "\(result.summary)")
        #expect(Set(tops).count == 3, "\(tops.map(\.name))")
        #expect(result.assignments.allSatisfy { !$0.exceedsWearLimit })
    }

    /// A rainy 9° day: the fleece over the breton is valid but has no rain cover, and the padded coat that keeps
    /// rain out goes over the breton only as the closest the closet has. The coat is packed and worn, not left at
    /// home for an outfit with no cover.
    @Test func aRainyDayPacksTheRainCoverItsClosestOutfitWears() {
        var coat = Light.paddedCoat
        coat.waterResistant = true
        let fleece = Worn.piece("Grey fleece", .midLayer, "#8E8E8E", warmth: 4)
        let closet = [Light.breton, fleece, Worn.jeans, Worn.sneakers, coat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9, precipitationChance: 0.8), occasions: [.casual])
        let packed = PackingOptimizer().pack(closet: closet, trip: trip)
        #expect(packed.items.contains(coat), "\(packed.summary)")
        #expect(packed.assignments.first?.outfit?.outfit.outerwear == coat)
    }

    /// A dry and a rainy 9° day in one laundry cycle, both dressed in the closest the closet has: each gets its
    /// own top, and the jeans aren't worn past their limit.
    @Test func closestOutfitDaysAcrossWeathersEachGetAFreshTop() {
        var coat = Light.paddedCoat
        coat.waterResistant = true
        let chinos = Worn.piece("Stone chinos", .bottom, "#C8B9A0", warmth: 2)
        let closet = [Light.campShirt, Worn.whiteTee, Worn.jeans, chinos, Worn.sneakers, coat]
        let dry = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let wet = Fixtures.days(
            1,
            weather: Weather(feelsLikeC: 9, precipitationChance: 0.8),
            occasions: [.casual],
            from: 1
        )
        var options = PackingOptions()
        options.maxWearsPerBottom = 1
        let result = PackingOptimizer(options: options).pack(closet: closet, trip: dry + wet)
        let outfits = result.assignments.compactMap { $0.outfit?.outfit }
        #expect(outfits.count == 2, "\(result.summary)")
        #expect(Set(outfits.compactMap(\.top)).count == 2, "\(outfits.map(\.id))")
        #expect(Set(outfits.compactMap(\.bottom)).count == 2, "\(outfits.map(\.id))")
        #expect(result.assignments.allSatisfy { !$0.exceedsWearLimit })
    }

    /// Two 0° days, too cold for anything in the closet: the tee under the parka (5) is within a step of the breton
    /// under it (6), so packing brings both and each day wears its own top.
    @Test func coldDaysWearTheFreshTopPackedForThem() {
        let closet = [Worn.whiteTee, Light.breton, Worn.jeans, Worn.sneakers, Light.parka]
        let trip = Fixtures.days(2, weather: Weather(feelsLikeC: 0), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: closet, trip: trip)
        let tops = result.assignments.compactMap { $0.outfit?.outfit.top }
        #expect(tops.count == 2, "\(result.summary)")
        #expect(Set(tops).count == 2, "\(tops.map(\.name))")
        #expect(result.assignments.allSatisfy { $0.outfit?.isWarmEnough == false && !$0.exceedsWearLimit })
    }

    /// A mild day dressed properly and a freezing one only in the closest the closet has, in one laundry cycle: the
    /// freezing day doesn't take the top the mild day wears when another within a step of it fits.
    @Test func aStrictDayAndAClosestDayDontShareATop() {
        let closet = [Worn.whiteTee, Light.breton, Worn.jeans, Worn.sneakers, Light.parka]
        let mild = Fixtures.days(1, weather: Weather(feelsLikeC: 20), occasions: [.casual])
        let freezing = Fixtures.days(1, weather: Weather(feelsLikeC: 0), occasions: [.casual], from: 1)
        let result = PackingOptimizer().pack(closet: closet, trip: mild + freezing)
        let tops = result.assignments.compactMap { $0.outfit?.outfit.top }
        #expect(tops.count == 2, "\(result.summary)")
        #expect(Set(tops).count == 2, "\(tops.map(\.name))")
    }

    /// A rainy 9° carry-on (one coat) with a padded coat that must be packed: the waterproof one the closest outfit
    /// could wear doesn't fit, so the day is dressed in the packed coat without cover, as before, not left bare.
    @Test func aRainCoatThatDoesNotFitLeavesTheDayDressedWithoutCover() {
        var waterproof = Light.parka
        waterproof.waterResistant = true
        let closet = [Worn.whiteTee, Worn.jeans, Worn.sneakers, Light.paddedCoat, waterproof]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9, precipitationChance: 0.8), occasions: [.casual])
        var options = PackingOptions.carryOn
        options.mustPack = [Light.paddedCoat.id]
        let result = PackingOptimizer(options: options).pack(closet: closet, trip: trip)
        #expect(result.uncovered.isEmpty, "\(result.summary)")
        #expect(result.assignments.first?.outfit?.outfit.outerwear == Light.paddedCoat)
    }

    /// A rainy 9° day only the closest outfit dresses: the waterproof boots the closet has go too, not only a coat.
    @Test func aRainyClosestDayPacksTheDryShoes() {
        let boots = Worn.piece("Waterproof boots", .shoes, "#C2185B", formality: 4, warmth: 3)
        var dryBoots = boots
        dryBoots.waterResistant = true
        let closet = [Worn.whiteTee, Worn.jeans, Worn.sneakers, dryBoots, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9, precipitationChance: 0.8), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: closet, trip: trip)
        #expect(result.assignments.first?.outfit?.outfit.shoes == dryBoots, "\(result.summary)")
    }

    /// A day planned in the closest outfit that only lost its bag keeps its clothes, as any day does: the pairing
    /// was settled when it was planned.
    @Test func aPlannedDayThatLostOnlyAnExtraKeepsItsClothes() throws {
        let tote = makeItem("Black tote", .bag, ["#1A1A1A"])
        let clothes = [Light.campShirt, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: clothes + [tote], isWorn: false)]
        let redressed = try #require(PackingOptimizer().redressed(slot: 0, of: slots, trip: trip, bag: clothes))
        #expect(Set(redressed.outfit.items) == Set(clothes))
    }

    /// A day that lost its flannel, with only light tops left in the bag and nothing better at home: dressed in the
    /// closest the bag has, warm enough.
    @Test func aDayThatLostItsFlannelIsDressedInTheClosestTheBagHas() throws {
        let bag = [Light.campShirt, Light.breton, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let trip = Fixtures.days(1, weather: Weather(feelsLikeC: 9), occasions: [.casual])
        let planned = [Light.flannel, Worn.jeans, Worn.sneakers, Light.paddedCoat]
        let slots = [TripSlot(dayIndex: 0, occasion: .casual, items: planned, isWorn: false)]
        let redressed = try #require(
            PackingOptimizer().redressed(slot: 0, of: slots, trip: trip, bag: bag, closet: bag)
        )
        #expect(redressed.outfit.outerwear == Light.paddedCoat)
        #expect(redressed.isWarmEnough)
    }
}
