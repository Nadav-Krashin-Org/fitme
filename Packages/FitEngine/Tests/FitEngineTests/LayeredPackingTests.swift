import Foundation
import Testing
@testable import FitEngine

/// Packing with outfits of two tops: both are worn once between washes, and a bag's outfits are all found.
struct LayeredPackingTests {
    typealias Worn = LayeredCloset

    private func days(_ count: Int, _ feelsLike: Double) -> [TripDay] {
        (0 ..< count).map {
            TripDay(
                date: Worn.date.addingTimeInterval(Double($0) * 86400),
                weather: Weather(feelsLikeC: feelsLike),
                occasions: [.casual]
            )
        }
    }

    /// Every outfit the rules allow from a pool, built without the generator: each choice of one or two tops in
    /// either order, a bottom, shoes, and a layer and a jacket or none.
    private func everyValidOutfit(from pool: [Item], context: OutfitContext) -> Set<String> {
        let of = { (category: ItemCategory) in pool.filter { $0.category == category } }
        let optional = { (category: ItemCategory) in [[Item]()] + of(category).map { [$0] } }
        let tops = of(.top).map { [$0] } + of(.top).flatMap { outer in of(.top).map { [outer, $0] } }
        var found = Set<String>()
        for top in tops {
            for bottom in of(.bottom) {
                for shoes in of(.shoes) {
                    for layer in optional(.midLayer) {
                        for jacket in optional(.outerwear) {
                            let outfit = Outfit(items: top + [bottom, shoes] + layer + jacket)
                            if Rules.isValid(outfit, context: context) {
                                found.insert(outfit.id)
                            }
                        }
                    }
                }
            }
        }
        return found
    }

    /// What packing counts on: from a bag, the search with no beam finds every outfit there is, pairs included.
    @Test(arguments: [8.0, 14, 18, 24, 30])
    func aBagsOutfitsAreAllFound(feelsLike: Double) {
        let bag = [
            Worn.whiteTee, Worn.navyTee, Worn.greyTank, Worn.blueOxford, Worn.chambray, Worn.linenShirt, Worn.henley,
            Worn.chinos, Worn.jeans,
            Worn.sneakers, Worn.loafers, Worn.cardigan, Worn.jacket,
        ]
        let context = Worn.day(.casual, feelsLike)
        let found = Set(OutfitGenerator().allOutfits(from: bag, context: context).map(\.id))
        let every = everyValidOutfit(from: bag, context: context)
        #expect(found == every)
        #expect(feelsLike >= 30 || every.contains { $0.contains("Blue oxford shirt+White tee+") }, "\(every.count)")
    }

    /// The same with a tee under a pulled-on long sleeve in the bag, with and without a jacket over it.
    @Test(arguments: [8.0, 12, 15, 18, 21, 24])
    func aBagsPulledOnPairsAreAllFound(feelsLike: Double) {
        let bag = [
            Worn.whiteTee, Worn.navyTee, PulledOnCloset.creamTee, Worn.blueOxford, Worn.henley,
            PulledOnCloset.navyHenley, PulledOnCloset.blackLongTee,
            Worn.chinos, Worn.jeans,
            Worn.sneakers, Worn.cardigan, Worn.jacket, PulledOnCloset.windbreaker, PulledOnCloset.lightJacket,
        ]
        let context = Worn.day(.casual, feelsLike)
        let found = Set(OutfitGenerator().allOutfits(from: bag, context: context).map(\.id))
        let every = everyValidOutfit(from: bag, context: context)
        #expect(found == every)
        let pulledOn = every.filter { $0.contains("Navy henley+White tee+") }
        #expect(pulledOn.isEmpty == (feelsLike >= 17), "\(pulledOn.count)")
        #expect(every.contains { $0.contains("Olive henley+White tee+") } == (feelsLike < 22))
    }

    @Test func theSameGoesForAPieceTriedOut() {
        let bag = [
            Worn.whiteTee,
            Worn.navyTee,
            Worn.blueOxford,
            Worn.chambray,
            Worn.chinos,
            Worn.jeans,
            Worn.sneakers,
            Worn.jacket,
        ]
        let context = Worn.day(.casual, 18)
        let generator = OutfitGenerator()
        for piece in [Worn.whiteTee, Worn.blueOxford, Worn.chinos] {
            let found = Set(generator.allOutfits(from: bag, context: context, mustInclude: piece).map(\.id))
            let every = everyValidOutfit(from: bag, context: context).filter { id in
                id.split(separator: "+").contains(Substring(piece.id))
            }
            #expect(found == every, "\(piece.name)")
        }
    }

    /// A tee worn under a shirt on Monday isn't fresh for Tuesday: both tops of a pair count as worn.
    @Test func bothTopsAreWornOncePerCycle() {
        let optimizer = PackingOptimizer()
        let layered = ScoredOutfit(
            outfit: Worn.pair,
            breakdown: OutfitScorer().score(Worn.pair, context: Worn.day(.casual, 18))
        )
        let teeAlone = Outfit(items: [Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let shirtAlone = Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.sneakers])
        let otherTee = Outfit(items: [Worn.navyTee, Worn.chinos, Worn.sneakers])
        var wears: [String: Int] = [:]
        for item in layered.outfit.items {
            wears[item.id, default: 0] += 1
        }
        #expect(!optimizer.isWithinWearLimits(teeAlone, wears: wears))
        #expect(!optimizer.isWithinWearLimits(shirtAlone, wears: wears))
        #expect(optimizer.isWithinWearLimits(otherTee, wears: wears))
    }

    /// How scarce a slot is, for filling the scarcest first: by the outfits it would be dressed in, so the pairs a
    /// closet adds on one shirt don't make the slot look easier to fill than before there were pairs.
    @Test func pairsDoNotMakeASlotLookLessScarce() {
        let scored = { (outfit: Outfit) in
            ScoredOutfit(outfit: outfit, breakdown: OutfitScorer().score(outfit, context: Worn.day(.casual, 18)))
        }
        let single = scored(Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.sneakers]))
        let pairs = [Worn.whiteTee, Worn.navyTee].map { scored(Outfit(items: [
            Worn.blueOxford,
            $0,
            Worn.chinos,
            Worn.sneakers,
        ])) }
        #expect(PackingOptimizer.choices(among: [single] + pairs) == 1)
        #expect(PackingOptimizer.choices(among: [single]) == 1)
        #expect(PackingOptimizer.choices(among: pairs) == 2)
        #expect(PackingOptimizer.choices(among: []) == 0)
    }

    @Test func aTripNeverWearsATopTwiceBetweenWashes() {
        let closet = [
            Worn.whiteTee,
            Worn.navyTee,
            Worn.blueOxford,
            Worn.chambray,
            Worn.chinos,
            Worn.jeans,
            Worn.sneakers,
        ]
        let result = PackingOptimizer().pack(closet: closet, trip: days(4, 18))
        #expect(result.uncovered.isEmpty, "\(result.summary)")
        let worn = result.assignments.compactMap(\.outfit).flatMap { PackingOptimizer.oncePerCycle($0.outfit) }
        #expect(Set(worn).count == worn.count, "\(worn)")
        // Two tops a day would dress two days from four tops; one a day dresses all four.
        #expect(result.assignments.compactMap(\.outfit).allSatisfy { $0.outfit.innerTop == nil })
    }

    /// With tops to spare, a day can be the shirt over a tee, and the plan keeps which is over which.
    @Test func aDayCanBeDressedInAPair() throws {
        let closet = [Worn.whiteTee, Worn.blueOxford, Worn.chinos, Worn.sneakers]
        let result = PackingOptimizer().plan(packed: closet, trip: days(1, 15))
        let outfit = try #require(result.assignments.first?.outfit?.outfit)
        // At 15° with no jacket neither top is warm enough alone; together they are.
        #expect(outfit.topsAsWorn == "Blue oxford shirt over White tee")
    }
}
