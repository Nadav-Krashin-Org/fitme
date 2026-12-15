import Foundation
import Testing
@testable import FitEngine

/// Where a short sleeve over a long sleeve belongs: casual and travel days only. A date takes the other two ways of
/// wearing two tops, and smart casual and the beach the open shirt.
struct ShortOverLongOccasionTests {
    typealias Worn = LayeredCloset
    typealias Short = ShortOverLongCloset
    let closet = [Short.graphicTee, Short.waffleHenley, Worn.chambray, Worn.chinos, Worn.sneakers, Worn.loafers]
    static let worn = "Black graphic tee over Cream waffle henley"

    private func found(_ occasion: Occasion) -> Set<String> {
        Set(OutfitGenerator().allOutfits(from: closet, context: Worn.day(occasion, 15)).map(\.outfit.topsAsWorn))
    }

    @Test(arguments: [Occasion.casual, .travel])
    func itIsForCasualAndTravelDays(occasion: Occasion) {
        let day = Worn.day(occasion, 15)
        #expect(Rules.isValid(Short.pair, context: day))
        #expect(Layering.suits(outer: Short.graphicTee, inner: Short.waffleHenley, context: day))
        #expect(found(occasion).contains(Self.worn))
    }

    @Test(arguments: [Occasion.date, .smartCasual, .beach, .work, .formal, .sport, .hike])
    func itIsNotForOtherDays(occasion: Occasion) {
        let day = Worn.day(occasion, 15)
        #expect(Rules.violations(of: Short.pair, context: day).contains(.occasionMismatch))
        #expect(!Layering.suits(outer: Short.graphicTee, inner: Short.waffleHenley, context: day))
        #expect(!found(occasion).contains(Self.worn))
    }

    /// On the days it is refused for the occasion alone, the same clothes with one top are no mismatch: it is the
    /// two tops that don't belong.
    @Test(arguments: [Occasion.date, .smartCasual, .beach])
    func theOccasionRefusesTheTwoTopsNotTheClothes(occasion: Occasion) {
        let alone = Outfit(items: [Short.waffleHenley, Worn.chinos, Worn.sneakers])
        #expect(!Rules.violations(of: alone, context: Worn.day(occasion, 15)).contains(.occasionMismatch))
    }
}

/// The days a short sleeve over a long sleeve is offered on, around either top, and what a swap of either gives.
struct ShortOverLongGeneratorTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset
    let generator = OutfitGenerator()
    let closet = [
        Short.graphicTee, Short.stripedTee, Short.waffleHenley, Short.greyLongTee, Worn.blueOxford, Worn.chinos,
        Worn.sneakers,
    ]

    private func worn(_ closet: [Item], _ context: OutfitContext, with piece: Item? = nil) -> Set<String> {
        Set(generator.suggest(from: closet, context: context, limit: 30, mustInclude: piece).map(\.outfit.topsAsWorn))
    }

    private func found(_ closet: [Item], _ context: OutfitContext, with piece: Item? = nil) -> Set<String> {
        Set(generator.allOutfits(from: closet, context: context, mustInclude: piece).map(\.outfit.topsAsWorn))
    }

    @Test func theTeeOverTheLongSleeveIsOfferedOnACoolCasualDay() {
        let basics = [Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers]
        let cool = Worn.day(.casual, 15)
        let offered = generator.suggest(from: basics, context: cool)
        #expect(offered.map(\.outfit.topsAsWorn) == ["Black graphic tee over Cream waffle henley"])
        #expect(offered.allSatisfy { $0.isWarmEnough && Rules.isValid($0.outfit, context: cool) })
        // On a mild or warm day each is worn alone.
        #expect(worn(basics, Worn.day(.casual, 20)) == ["Black graphic tee", "Cream waffle henley"])
        #expect(worn(basics, Worn.day(.casual, 25)) == ["Black graphic tee", "Cream waffle henley"])
    }

    @Test func outfitsWithThisFindThePairFromEitherTop() {
        let cool = Worn.day(.casual, 15)
        #expect(found(closet, cool, with: Short.graphicTee) == [
            "Black graphic tee over Cream waffle henley", "Black graphic tee over Grey long-sleeve tee",
            "Blue oxford shirt over Black graphic tee",
        ])
        // A graphic or striped tee isn't worn under a pulled-on long sleeve: the henley's only pairs are these.
        #expect(found(closet, cool, with: Short.waffleHenley) == [
            "Black graphic tee over Cream waffle henley", "Navy striped tee over Cream waffle henley",
        ])
        // Asked for trousers, both tees are found over a long sleeve.
        let withChinos = found(closet, cool, with: Worn.chinos)
        #expect(withChinos.contains("Black graphic tee over Cream waffle henley"))
        #expect(withChinos.contains("Navy striped tee over Grey long-sleeve tee"))
    }

    /// A top the pool doesn't hold ("Before you buy") takes either role.
    @Test func aTopFromOutsideThePoolIsTriedOverAndUnder() {
        let cool = Worn.day(.casual, 15)
        let withoutTee = [Short.waffleHenley, Worn.chinos, Worn.sneakers]
        let over = generator.build(from: withoutTee, context: cool, mustInclude: Short.graphicTee, beam: 60)
        #expect(over.map(\.outfit.topsAsWorn) == ["Black graphic tee over Cream waffle henley"])
        let withoutHenley = [Short.graphicTee, Worn.chinos, Worn.sneakers]
        let under = generator.allOutfits(from: withoutHenley, context: cool, mustInclude: Short.waffleHenley)
        #expect(under.map(\.outfit.topsAsWorn) == ["Black graphic tee over Cream waffle henley"])
    }

    @Test func swappingTheTeePutsAnotherOverTheSameLongSleeve() {
        let swaps = generator.swaps(
            replacing: Short.graphicTee, in: Short.pair, from: closet, context: Worn.day(.casual, 15)
        )
        // Not the oxford (nothing opens over a henley), and not the henley alone, which is too cold for 15°.
        #expect(swaps.map(\.outfit.topsAsWorn) == ["Navy striped tee over Cream waffle henley"])
        #expect(swaps.allSatisfy { $0.outfit.bottom == Worn.chinos && $0.outfit.shoes == Worn.sneakers })
    }

    @Test func swappingTheLongSleevePutsAnotherUnderTheTee() {
        let swaps = generator.swaps(
            replacing: Short.waffleHenley, in: Short.pair, from: closet, context: Worn.day(.casual, 15)
        )
        #expect(swaps.map(\.outfit.topsAsWorn) == ["Black graphic tee over Grey long-sleeve tee"])
    }

    /// Under a jacket at 8° the pair is worn. Without the tee the henley and the jacket are a step short of the
    /// day and still an outfit, so going without is offered; the tee alone under the jacket isn't warm enough.
    @Test func theTeeCanComeOffWhenTheRestStillWorks() {
        let cold = Worn.day(.casual, 8)
        let worn = Outfit(items: Short.pair.items + [Worn.jacket])
        #expect(Rules.isValid(worn, context: cold))
        let withoutTee = generator.swaps(replacing: Short.graphicTee, in: worn, from: closet, context: cold)
        #expect(Set(withoutTee.map(\.outfit.topsAsWorn)) == [
            "Navy striped tee over Cream waffle henley", "Cream waffle henley",
        ])
        let withoutHenley = generator.swaps(replacing: Short.waffleHenley, in: worn, from: closet, context: cold)
        #expect(Set(withoutHenley.map(\.outfit.topsAsWorn)) == ["Black graphic tee over Grey long-sleeve tee"])
    }

    @Test func thePairIsSaidInTheReasonsWithItsKind() {
        let said = OutfitReason.layeredTops(inner: Short.waffleHenley, outer: Short.graphicTee, kind: .shortOverLong)
        #expect(OutfitScorer.reasons(for: Short.pair, context: Worn.day(.casual, 15)).first == said)
        #expect(OutfitScorer.reasons(for: Short.pair, context: nil).first == said)
    }

    /// "Sometimes": nothing is added to its score for being two tops. Among every outfit the search finds, the
    /// first shown is one that ranks best; a tee over a long sleeve only when nothing else ranks as well
    /// (`ShortOverLongRankTests`).
    @Test func itLeadsOnlyWhenItRanksBest() {
        let closet = closet + [Worn.whiteTee, Pulled.navyHenley, Worn.jeans, Pulled.lightJacket]
        for feelsLike in [12.0, 15, 17] {
            let cool = Worn.day(.casual, feelsLike)
            let candidates = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
            #expect(candidates.contains { $0.outfit.layering == .shortOverLong }, "\(feelsLike)°")
            let shown = generator.suggest(from: closet, context: cool)
            let best = candidates.filter { $0.rankScore == candidates.first?.rankScore }
            #expect(best.contains { $0.id == shown.first?.id }, "\(feelsLike)°")
            if shown.first?.outfit.layering == .shortOverLong {
                #expect(best.allSatisfy { $0.outfit.layering == .shortOverLong }, "\(feelsLike)°")
            }
        }
    }
}

/// The search for a short sleeve over a long sleeve has a budget of its own, so the open shirt's and the pulled-on
/// pair's are searched as before.
struct ShortOverLongBudgetTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset
    let generator = OutfitGenerator()

    static let tees = (1 ... 12).map { Worn.piece("Graphic tee \($0)", .top, "#111111", pattern: .graphic) }
    static let longSleeves = (1 ... 6).map { Worn.piece("Grey long-sleeve tee \($0)", .top, "#9A9A9A", warmth: 2) }
    static let shirts = (10 ..< 16).map { Worn.piece("Oxford shirt \($0)", .top, "#A9C4E0", formality: 3, warmth: 2) }

    private func pairs(_ kind: Layering.Kind, _ tops: [Item], _ context: OutfitContext, beam: Int?) -> [[Item]] {
        generator.layeredPairs(kind, of: tops.sorted { $0.id < $1.id }, around: nil, context: context, beam: beam)
    }

    @Test func theSearchHasASmallBudget() {
        let budget = OutfitGenerator.budget(for: .shortOverLong)
        #expect(budget.partnersPerOuter == 2)
        #expect(budget.mostPairs == 4)
        #expect(budget.mostPairsUnpruned == 20)
        let cool = Worn.day(.casual, 15)
        let tops = Self.tees + Self.longSleeves
        #expect(pairs(.shortOverLong, tops, cool, beam: 60).count == 4)
        #expect(pairs(.shortOverLong, tops, cool, beam: nil).count == 20)

        let shoes = (1 ... 6).map { Worn.piece("Sneakers \($0)", .shoes, "#F2F2F2", warmth: 2) }
        let bottoms = (1 ... 4).map { Worn.piece("Chinos \($0)", .bottom, "#C9B899", formality: 3, warmth: 2) }
        let found = generator.build(from: tops + bottoms + shoes, context: cool, mustInclude: nil, beam: 16)
        let layered = found.filter { $0.outfit.layering == .shortOverLong }
        #expect(!layered.isEmpty)
        #expect(layered.count <= 16 / budget.beamDivisor)
    }

    /// Each kind's search builds only on pairs of its own kind, whatever else the closet holds.
    @Test func eachKindIsSearchedApart() {
        let tops = Self.tees + Self.longSleeves + Self.shirts
            + [Worn.whiteTee, Pulled.creamTee, Pulled.navyHenley, Short.waffleHenley]
        for beam in [60, nil] as [Int?] {
            for kind in Layering.Kind.allCases {
                let found = pairs(kind, tops, Worn.day(.casual, 15), beam: beam)
                #expect(!found.isEmpty, "\(kind)")
                #expect(found.allSatisfy { Layering.kind(outer: $0[0], inner: $0[1]) == kind }, "\(kind)")
            }
        }
    }

    /// A date, smart casual and the beach take other pairs, and a mild day none of this kind: no tee is looked at
    /// over a long sleeve there.
    @Test func onlyTheDaysItBelongsOnAreSearched() {
        let tops = Self.tees + Self.longSleeves + Self.shirts
        for occasion in [Occasion.date, .smartCasual, .beach, .work] {
            #expect(pairs(.shortOverLong, tops, Worn.day(occasion, 15), beam: 60).isEmpty, "\(occasion)")
        }
        #expect(!pairs(.shortOverLong, tops, Worn.day(.travel, 15), beam: 60).isEmpty)
        #expect(!pairs(.shortOverLong, tops, Worn.day(.casual, 17.9), beam: 60).isEmpty)
        #expect(pairs(.shortOverLong, tops, Worn.day(.casual, 18), beam: 60).isEmpty)
        #expect(pairs(.shortOverLong, tops, Worn.day(.casual, 18), beam: nil).isEmpty)
        #expect(!pairs(.openShirt, tops, Worn.day(.casual, 18), beam: 60).isEmpty)
    }
}
