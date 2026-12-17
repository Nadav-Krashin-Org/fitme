import Foundation
import Testing
@testable import FitEngine

/// "Sometimes": a list shows at most one short sleeve over a long sleeve, and never the same two tops both ways
/// round.
struct ShortOverLongShownTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset
    let generator = OutfitGenerator()

    /// An outfit given the score it is ranked by.
    private func scored(_ items: [Item], _ score: Double) -> ScoredOutfit {
        let outfit = Outfit(items: items)
        var breakdown = OutfitScorer().score(outfit, context: Worn.day(.casual, 15))
        (breakdown.total, breakdown.ranked) = (score, score)
        return ScoredOutfit(outfit: outfit, breakdown: breakdown)
    }

    private func layered(_ shown: [ScoredOutfit]) -> [String] {
        shown.filter { $0.outfit.layering == .shortOverLong }.map(\.outfit.topsAsWorn)
    }

    /// Three tees over the henley rank above everything else. One of them is shown, the best, and the rest of
    /// the five are the next best outfits of any other kind.
    @Test func ofThreeThatWouldMakeTheFiveOneIsShown() {
        let over = [Short.graphicTee, Short.stripedTee, Short.printTee].enumerated().map { index, tee in
            scored([tee, Short.waffleHenley, index == 1 ? Worn.jeans : Worn.chinos, Worn.sneakers], 96 - Double(index))
        }
        let others = [Worn.whiteTee, Worn.navyTee, Worn.chambray, Worn.linenShirt, Worn.henley].enumerated().map {
            scored([Pulled.lightJacket, $1, $0 % 2 == 0 ? Worn.chinos : Worn.jeans, Worn.sneakers], 90 - Double($0))
        }
        let shown = OutfitGenerator.diversified(over + others, limit: 5)
        #expect(shown.count == 5)
        #expect(layered(shown) == ["Black graphic tee over Cream waffle henley"])
        #expect(shown.first?.id == over[0].id)
        #expect(Set(shown.dropFirst().map(\.id)).isSubset(of: Set(others.map(\.id))))
        // With too few other outfits the list is shorter: never a second to fill it.
        let short = OutfitGenerator.diversified(over + others.prefix(2), limit: 5)
        #expect(short.count == 3)
        #expect(layered(short) == ["Black graphic tee over Cream waffle henley"])
        #expect(OutfitGenerator.diversified(over, limit: 5).map(\.id) == [over[0].id])
    }

    /// It takes its place by its rank like any outfit: behind a better one, and not at all when five rank above
    /// it and differ enough.
    @Test func itIsShownWhereItRanks() {
        let over = scored(Short.pair.items, 91)
        let others = [Worn.whiteTee, Worn.navyTee, Worn.chambray].enumerated().map {
            scored([Pulled.lightJacket, $1, $0 % 2 == 0 ? Worn.chinos : Worn.jeans, Worn.sneakers], 95 - Double($0))
        }
        let ranked = (others + [over]).sorted(by: OutfitGenerator.ranking)
        let shown = OutfitGenerator.diversified(ranked, limit: 5)
        #expect(shown.first?.id == others[0].id)
        #expect(layered(shown).count == 1)
        #expect(OutfitGenerator.diversified(ranked, limit: 1).map(\.id) == [others[0].id])
    }

    /// Of two that rank the same, the one the list had first is the one shown: the order the search ranked them
    /// in (`OutfitGenerator.ranking(on:)`, ties turned by the day) decides, as for any two outfits.
    @Test func ofTwoThatRankTheSameTheFirstInTheListIsShown() {
        let first = scored([Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers], 95)
        let second = scored([Short.stripedTee, Short.greyLongTee, Worn.jeans, Worn.loafers], 95)
        #expect(OutfitGenerator.diversified([first, second], limit: 5).map(\.id) == [first.id])
        #expect(OutfitGenerator.diversified([second, first], limit: 5).map(\.id) == [second.id])
    }

    /// The other ways of wearing two tops aren't counted: three open shirts over tees are all shown.
    @Test func otherPairsAreNotCapped() {
        let open = [Worn.blueOxford, Worn.chambray, Worn.linenShirt].enumerated().map { index, shirt in
            scored([shirt, Worn.whiteTee, index == 1 ? Worn.jeans : Worn.chinos, Worn.sneakers], 96 - Double(index))
        }
        #expect(OutfitGenerator.diversified(open, limit: 5).count == 3)
        let pulledOn = [Pulled.navyHenley, Pulled.blackLongTee].map {
            scored([$0, Worn.whiteTee, Worn.chinos, Worn.sneakers], 95)
        }
        #expect(OutfitGenerator.diversified(pulledOn, limit: 5).count == 2)
    }

    /// A navy henley over a white tee and the white tee over the navy henley are both outfits at 16°. A list
    /// shows the two tops one way round only, whatever else is worn with them: the first chosen stays.
    @Test func theSameTwoTopsAreNotShownBothWaysRound() {
        let henleyOver = scored([Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers], 95)
        let teeOver = scored([Worn.whiteTee, Pulled.navyHenley, Worn.jeans, Worn.loafers], 94)
        let henleyOverAgain = scored([Pulled.navyHenley, Worn.whiteTee, Worn.jeans, Worn.loafers], 80)
        #expect(henleyOver.outfit.layering == .pulledOn)
        #expect(teeOver.outfit.layering == .shortOverLong)
        let shown = OutfitGenerator.diversified([henleyOver, teeOver, henleyOverAgain], limit: 5)
        #expect(shown.map(\.id) == [henleyOver.id, henleyOverAgain.id])
        // When the tee over the henley ranks best it is the one shown, and the henley over the tee never is.
        let teeOverFirst = scored(teeOver.outfit.items, 97)
        let turned = OutfitGenerator.diversified([teeOverFirst, henleyOver, henleyOverAgain], limit: 5)
        #expect(turned.map(\.id) == [teeOverFirst.id])
        // An outfit already on the screen blocks its tops the other way round, and uses up no allowance.
        let beside = OutfitGenerator.diversified([teeOver, henleyOverAgain], limit: 5, avoiding: [henleyOver.outfit])
        #expect(beside.map(\.id) == [henleyOverAgain.id])
        let other = scored([Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers], 90)
        let besideOne = OutfitGenerator.diversified([other, henleyOverAgain], limit: 5, avoiding: [teeOver.outfit])
        #expect(besideOne.map(\.id) == [other.id])
    }

    @Test func aSearchShowsTheSameTwoTopsOneWayRound() throws {
        let closet = [Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers]
        let cool = Worn.day(.casual, 16)
        let candidates = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
        #expect(Set(candidates.map(\.outfit.topsAsWorn)) == [
            "Navy henley over White tee",
            "White tee over Navy henley",
        ])
        let shown = generator.suggest(from: closet, context: cool)
        #expect(try shown.map(\.id) == [#require(candidates.first).id])
    }

    static let tees = [Short.graphicTee, Short.stripedTee, Short.printTee]

    /// Three tees, one henley and nothing else warm enough for 15°: every outfit is a tee over the henley, and
    /// one is shown.
    @Test func aClosetOfOnlySuchOutfitsShowsOne() {
        let closet = Self.tees + [Short.waffleHenley, Worn.chinos, Worn.jeans, Worn.sneakers]
        let cool = Worn.day(.casual, 15)
        let candidates = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
        #expect(candidates.count == 6)
        #expect(candidates.allSatisfy { $0.outfit.layering == .shortOverLong })
        let shown = generator.suggest(from: closet, context: cool)
        #expect(shown.map(\.id) == [candidates[0].id])
    }

    /// With a light jacket in the closet each top is an outfit under it: the list is filled to five from those,
    /// around the one tee over the henley.
    @Test func theRestOfTheFiveAreOtherOutfits() {
        let closet = Self.tees + [Short.waffleHenley, Worn.chinos, Worn.jeans, Worn.sneakers, Pulled.lightJacket]
        let cool = Worn.day(.casual, 15)
        let candidates = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
        #expect(candidates.count { $0.outfit.layering == .shortOverLong } >= 6)
        let shown = generator.suggest(from: closet, context: cool)
        #expect(shown.count == 5)
        #expect(layered(shown).count == 1)
        #expect(shown.allSatisfy { Rules.isValid($0.outfit, context: cool) })
        // "Outfits with this" for the henley: under the tees it is one outfit of the list, not all of it.
        let withHenley = generator.suggest(from: closet, context: cool, mustInclude: Short.waffleHenley)
        #expect(layered(withHenley).count == 1)
        #expect(withHenley.count > 1)
    }

    /// At 3° nothing in the closet is warm enough and the warmest are offered: one tee over the henley, and the
    /// henley alone, a step cooler.
    @Test func theColdFallbackShowsOneToo() {
        let closet = Self.tees + [Short.waffleHenley, Worn.chinos, Worn.jeans, Worn.sneakers]
        let shown = generator.suggest(from: closet, context: Worn.day(.casual, 3))
        #expect(!shown.isEmpty)
        #expect(shown.allSatisfy { !$0.isWarmEnough })
        #expect(layered(shown).count == 1)
        #expect(shown.contains { $0.outfit.topsAsWorn == "Cream waffle henley" })
    }

    /// The trip's sheet of other outfits for a day: the day's own outfit uses up no allowance, so one other tee
    /// over a long sleeve is offered, and its two tops the other way round never are.
    @Test func aTripDaysAlternativesShowOneBesideTheCurrentOutfit() {
        let bag = Self.tees + [
            Short.waffleHenley, Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.jeans, Worn.sneakers,
            Pulled.lightJacket,
        ]
        let cool = Worn.day(.casual, 15)
        let current = Short.pair
        let offered = generator.alternatives(to: current, from: bag, context: cool)
        #expect(offered.count == 6)
        #expect(layered(offered).count == 1)
        #expect(!offered.contains { $0.id == current.id })

        let henleyOver = Outfit(items: [Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let all = generator.allOutfits(from: bag, context: cool)
        #expect(all.contains { $0.outfit.topsAsWorn == "White tee over Navy henley" })
        let besideHenley = generator.alternatives(to: henleyOver, from: bag, context: cool, limit: all.count)
        #expect(!besideHenley.contains { $0.outfit.topsAsWorn == "White tee over Navy henley" })
        #expect(besideHenley.contains { $0.outfit.topsAsWorn == "Navy henley over White tee" })
        #expect(layered(besideHenley).count == 1)
    }

    /// A swap of one piece of an outfit on the screen is offered beside the others shown: a version that would
    /// be a second short sleeve over a long sleeve there is left out. The outfit being changed doesn't count
    /// against itself.
    ///
    /// Until 2026-12-17 this was shown with a henley a shop filed as a t-shirt, which went under an open shirt and
    /// under a tee both, so a swap of the shirt could make a tee over a long sleeve. Read as long-sleeved since, so
    /// the rule against a short sleeve over a short one and the ways two tops layer agree, it goes under no open
    /// shirt, and the swap is of the tee over the waffle henley instead.
    @Test func aSwapDoesNotMakeASecondBesideTheOthersShown() {
        let closet = [Short.graphicTee, Short.stripedTee, Short.waffleHenley, Worn.chinos, Worn.sneakers]
        let cool = Worn.day(.casual, 15)
        let swap = { (shown: [Outfit]) in
            generator.swaps(replacing: Short.graphicTee, in: Short.pair, from: closet, context: cool, beside: shown)
                .map(\.outfit.topsAsWorn)
        }
        #expect(Set(swap([])).contains("Navy striped tee over Cream waffle henley"))
        #expect(!swap([Short.thinPair]).contains("Navy striped tee over Cream waffle henley"))
        let beside = generator.swapOptions(
            replacing: Short.graphicTee, in: Short.pair, from: closet, context: cool, rejected: [],
            beside: [Short.thinPair]
        )
        #expect(beside.leftOut.first { $0.version.outfit.contains(Short.stripedTee) }?.reason
            == .secondTeeOverLongSleeve)
        // Swapping a piece of the one already shown keeps it what it is.
        let own = generator.swaps(
            replacing: Short.graphicTee, in: Short.thinPair,
            from: [Short.graphicTee, Short.stripedTee, Short.thinLongTee, Worn.chinos, Worn.sneakers],
            context: Worn.day(.casual, 17),
            beside: [Outfit(items: [Worn.blueOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers])]
        )
        #expect(own.map(\.outfit.topsAsWorn).contains("Navy striped tee over White long-sleeve tee"))
    }

    /// A swap that would make the outfit one already shown beside it isn't offered: the list would show it twice.
    @Test func aSwapDoesNotRepeatAnOutfitShown() throws {
        let open = Outfit(items: [Worn.blueOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let chambray = Outfit(items: [Worn.chambray, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let closet = [Worn.blueOxford, Worn.chambray, Worn.whiteTee, Short.graphicTee, Worn.chinos, Worn.sneakers]
        let swap = { (shown: [Outfit]) in
            generator.swaps(
                replacing: Worn.blueOxford, in: open, from: closet, context: Worn.day(.casual, 17), beside: shown
            )
            .map(\.id)
        }
        try #require(swap([]).contains(chambray.id))

        #expect(!swap([chambray]).contains(chambray.id))
        #expect(!swap([chambray]).isEmpty)
    }
}

/// Packing with a short sleeve over a long sleeve: a day is dressed in it when nothing with one top dresses it,
/// and both tops are worn once between washes.
struct ShortOverLongPackingTests {
    typealias Worn = LayeredCloset
    typealias Short = ShortOverLongCloset

    private func days(_ count: Int, _ feelsLike: Double) -> [TripDay] {
        (0 ..< count).map {
            TripDay(
                date: Worn.date.addingTimeInterval(Double($0) * 86400),
                weather: Weather(feelsLikeC: feelsLike),
                occasions: [.casual]
            )
        }
    }

    @Test func aDayCanBeDressedInThePair() throws {
        let bag = [Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers]
        let result = PackingOptimizer().plan(packed: bag, trip: days(1, 15))
        let outfit = try #require(result.assignments.first?.outfit?.outfit)
        // At 15° with no jacket neither top is warm enough alone; together they are.
        #expect(outfit.topsAsWorn == "Black graphic tee over Cream waffle henley")
        #expect(PackingOptimizer.oncePerCycle(outfit) == ["Black graphic tee", "Cream waffle henley"])
    }

    /// Two cool days with no jacket in the closet: each needs a tee over a long sleeve, and neither top of the
    /// first day's is fresh for the second. The bag takes two of each.
    @Test func aTripPacksBothTopsOfEachDaysPair() {
        let closet = [
            Short.graphicTee, Short.stripedTee, Short.waffleHenley, Short.greyLongTee, Worn.chinos, Worn.sneakers,
        ]
        let result = PackingOptimizer().pack(closet: closet, trip: days(2, 15))
        #expect(result.uncovered.isEmpty, "\(result.summary)")
        let worn = result.assignments.compactMap(\.outfit).map(\.outfit)
        #expect(worn.count == 2)
        #expect(worn.allSatisfy { $0.layering == .shortOverLong })
        let tops = worn.flatMap { PackingOptimizer.oncePerCycle($0) }
        #expect(tops.count == 4)
        #expect(Set(tops).count == 4, "\(tops)")
        #expect(result.items.count { $0.category == .top } == 4)

        // With one long sleeve the second day can't be dressed fresh, and the plan says so.
        let short = PackingOptimizer().pack(closet: closet.filter { $0 != Short.greyLongTee }, trip: days(2, 15))
        #expect(short.uncovered.count == 1 || short.assignments.contains(where: \.exceedsWearLimit))
    }

    /// With a jacket that dresses the day over one top, the bag takes one top a day, as before.
    @Test func aDayOneTopDressesIsNotDressedInTwo() {
        let closet = [
            Short.graphicTee, Short.stripedTee, Short.waffleHenley, Short.greyLongTee, Worn.chinos, Worn.sneakers,
            PulledOnCloset.lightJacket,
        ]
        let result = PackingOptimizer().pack(closet: closet, trip: days(2, 15))
        #expect(result.uncovered.isEmpty, "\(result.summary)")
        #expect(result.assignments.compactMap(\.outfit).allSatisfy { $0.outfit.innerTop == nil })
    }
}
