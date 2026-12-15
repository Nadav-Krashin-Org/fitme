import Foundation
import Testing
@testable import FitEngine

/// The days an open shirt over a tee is offered on, and the ones it isn't.
struct LayeredGeneratorTests {
    typealias Worn = LayeredCloset
    let generator = OutfitGenerator()

    private func worn(_ closet: [Item], _ context: OutfitContext, with piece: Item? = nil) -> Set<String> {
        Set(generator.suggest(from: closet, context: context, limit: 20, mustInclude: piece).map(\.outfit.topsAsWorn))
    }

    @Test func aTeeUnderTheOpenOxfordIsOfferedOnAMildCasualDay() {
        let offered = generator.suggest(from: Worn.basics, context: Worn.day(.casual, 18))
        #expect(offered.map(\.outfit.topsAsWorn).contains("Blue oxford shirt over White tee"))
        #expect(offered.allSatisfy { Rules.isValid($0.outfit, context: Worn.day(.casual, 18)) })
        // Each top is still offered on its own.
        #expect(Set(offered.map(\.outfit.topsAsWorn)) == [
            "Blue oxford shirt over White tee", "Blue oxford shirt", "White tee",
        ])
    }

    @Test func inTheHeatOnlyTheLightPairIsOffered() {
        let closet = Worn.basics + [Worn.linenShirt, Worn.greyTank]
        let offered = worn(closet, Worn.day(.casual, 32))
        #expect(offered.contains("Sand linen shirt over Grey tank top"))
        #expect(offered.contains("Sand linen shirt over White tee"))
        #expect(!offered.contains { $0.hasPrefix("Blue oxford shirt over") })
        #expect(offered.contains("Blue oxford shirt"))
    }

    @Test(arguments: [Occasion.work, .formal, .sport, .hike])
    func noPairIsOfferedWhereATeeMustNotShow(occasion: Occasion) {
        // The fixture closet dresses these occasions, and has tees and shirts that pair on a casual day.
        let offered = generator.suggest(from: Fixtures.closet, context: Fixtures.context(occasion), limit: 40)
        #expect(!offered.isEmpty)
        #expect(offered.allSatisfy { $0.outfit.innerTop == nil })
        #expect(
            generator.allOutfits(from: Worn.basics + [Worn.loafers], context: Worn.day(occasion, 20))
                .allSatisfy { $0.outfit.innerTop == nil }
        )
    }

    @Test func aMidLayerOverAPairIsNeverOffered() {
        let closet = Worn.basics + [Worn.cardigan, Worn.jacket, Worn.navyTee, Worn.chambray]
        for feelsLike in stride(from: 4.0, through: 24, by: 2) {
            let all = generator.allOutfits(from: closet, context: Worn.day(.casual, feelsLike))
            #expect(all.allSatisfy { $0.outfit.innerTop == nil || $0.outfit.midLayer == nil }, "\(feelsLike)°")
        }
        // A jacket over the pair is, on a day that needs one.
        let cool = generator.allOutfits(from: closet, context: Worn.day(.casual, 14))
        #expect(cool.contains { $0.outfit.innerTop != nil && $0.outfit.outerwear == Worn.jacket })
    }

    @Test func outfitsWithThisFindThePairFromEitherTop() {
        let closet = Worn.basics + [Worn.navyTee, Worn.chambray, Worn.henley]
        let day = Worn.day(.casual, 18)
        // The thin henley over the white tee joined these with phase 2 (a tee under a pulled-on long sleeve): at 18°
        // the henley alone is a step short of the day's warmth.
        #expect(worn(closet, day, with: Worn.whiteTee) == [
            "White tee", "Blue oxford shirt over White tee", "Chambray shirt over White tee",
            "Olive henley over White tee",
        ])
        #expect(worn(closet, day, with: Worn.blueOxford) == [
            "Blue oxford shirt", "Blue oxford shirt over White tee", "Blue oxford shirt over Navy tee",
        ])
        // A top with no partner is offered alone, as before: on a day warm enough without a tee, the henley.
        #expect(worn(closet, day, with: Worn.henley) == ["Olive henley", "Olive henley over White tee"])
        #expect(worn(closet, Worn.day(.casual, 23), with: Worn.henley) == ["Olive henley"])
        // Asked for trousers, both kinds of outfit are still found.
        #expect(worn(closet, day, with: Worn.chinos).contains("Blue oxford shirt over White tee"))
    }

    /// "Before you buy" and "Outfits with this" try a piece the pool doesn't hold: it takes either role.
    @Test func aTopFromOutsideThePoolIsTriedOverAndUnder() {
        let context = Worn.day(.casual, 18)
        let withoutShirt = [Worn.whiteTee, Worn.chinos, Worn.sneakers]
        let over = generator.build(from: withoutShirt, context: context, mustInclude: Worn.blueOxford, beam: 60)
        #expect(over.map(\.outfit.topsAsWorn).contains("Blue oxford shirt over White tee"))
        let withoutTee = [Worn.blueOxford, Worn.chinos, Worn.sneakers]
        let under = generator.build(from: withoutTee, context: context, mustInclude: Worn.whiteTee, beam: 60)
        #expect(under.map(\.outfit.topsAsWorn).contains("Blue oxford shirt over White tee"))
        let all = generator.allOutfits(from: withoutTee, context: context, mustInclude: Worn.whiteTee)
        #expect(all.map(\.outfit.topsAsWorn).contains("Blue oxford shirt over White tee"))
    }

    /// The pair search has half the beam, and the shoes kept for variety come out of it, not on top of it.
    @Test func thePairSearchStaysWithinItsBeam() {
        let shoes = (1 ... 6).map { Worn.piece("Sneakers \($0)", .shoes, "#F2F2F2", warmth: 2) }
        let bottoms = (1 ... 4).map { Worn.piece("Chinos \($0)", .bottom, "#C9B899", formality: 3, warmth: 2) }
        let closet = [Worn.whiteTee, Worn.blueOxford] + bottoms + shoes
        let found = generator.build(from: closet, context: Worn.day(.casual, 18), mustInclude: nil, beam: 8)
        let pairs = found.filter { $0.outfit.innerTop != nil }
        #expect(!pairs.isEmpty)
        #expect(pairs.count <= 8 / OutfitGenerator.budget(for: .openShirt).beamDivisor)
        // Within it, more than one pair of shoes still gets through.
        #expect(Set(pairs.compactMap(\.outfit.shoes)).count > 1)
    }

    /// A pool with more pairs than the bound stops at it, in the order of the ids.
    @Test func aSearchWithNoBeamTriesABoundedNumberOfPairs() {
        let tees = (10 ..< 30).map { Worn.piece("Tee \($0)", .top, "#F5F5F2") }
        let shirts = (10 ..< 16).map { Worn.piece("Oxford shirt \($0)", .top, "#A9C4E0", formality: 3, warmth: 2) }
        let context = Worn.day(.casual, 18)
        let pairs = generator.layeredPairs(
            .openShirt,
            of: (tees + shirts).sorted { $0.id < $1.id },
            around: nil,
            context: context,
            beam: nil
        )
        let most = OutfitGenerator.budget(for: .openShirt).mostPairsUnpruned
        #expect(most == 60)
        #expect(pairs.count == most)
        let every = shirts.flatMap { shirt in tees.map { [shirt.id, $0.id] } }
        #expect(pairs.map { $0.map(\.id) } == Array(every.prefix(most)))
    }

    @Test func aHiddenPairIsHiddenAsWorn() {
        var profile = StyleProfile()
        profile.record(.disliked, for: Worn.pair, on: Worn.date)
        var day = Worn.day(.casual, 18)
        day.profile = profile
        #expect(profile.rejects(Worn.pair))
        #expect(!profile.rejects(Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.sneakers])))
        #expect(!profile.rejects(Outfit(items: [Worn.whiteTee, Worn.blueOxford, Worn.chinos, Worn.sneakers])))
        #expect(worn(Worn.basics, day) == ["Blue oxford shirt", "White tee"])

        profile.revert(.disliked, for: Worn.pair, recordedOn: Worn.date)
        #expect(!profile.rejects(Worn.pair))
    }

    /// What was learned from a pair teaches the two pieces whichever is worn over the other.
    @Test func learningIsAboutThePiecesNotTheirOrder() {
        var profile = StyleProfile()
        profile.record(.liked, for: Worn.pair, on: Worn.date)
        #expect(profile.affinity(Worn.whiteTee, Worn.blueOxford) > 0)
        #expect(profile.affinity(Worn.blueOxford, Worn.whiteTee) == profile.affinity(Worn.whiteTee, Worn.blueOxford))
    }

    /// Nothing is scored for the layering itself: the silhouette is judged on the top that's seen, and the weather
    /// as for the shirt alone on a day both suit. The tee still counts in what judges every piece (colors, dress
    /// code).
    @Test func layeringEarnsNoPointsOfItsOwn() {
        let day = Worn.day(.casual, 20)
        let scorer = OutfitScorer()
        let looseOxford = Item(
            id: "Loose oxford shirt", name: "Loose oxford shirt", category: .top, colors: Worn.blueOxford.colors,
            formality: 3, warmth: 2, fit: .relaxed
        )
        let alone = scorer.score(Outfit(items: [looseOxford, Worn.chinos, Worn.sneakers]), context: day)
        let layered = scorer.score(
            Outfit(items: [looseOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers]),
            context: day
        )
        #expect(layered.weather == alone.weather)
        #expect(layered.fit == alone.fit)
        #expect(layered.fit == OutfitScorer.fitBalance(Outfit(items: [looseOxford, Worn.chinos])))
        #expect(OutfitScorer.fitBalance(Outfit(items: [Worn.whiteTee, looseOxford, Worn.chinos])) == 0.95)
    }

    @Test func thePairIsSaidInTheReasons() {
        let reasons = OutfitScorer.reasons(for: Worn.pair, context: Worn.day(.casual, 18))
        #expect(reasons.first == .layeredTops(inner: Worn.whiteTee, outer: Worn.blueOxford, kind: .openShirt))
        #expect(OutfitScorer.reasons(for: Worn.pair, context: nil).first
            == .layeredTops(inner: Worn.whiteTee, outer: Worn.blueOxford, kind: .openShirt))
        let alone = Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.sneakers])
        #expect(!OutfitScorer.reasons(for: alone, context: Worn.day(.casual, 18)).contains {
            if case .layeredTops = $0 {
                true
            } else {
                false
            }
        })
    }
}

/// Swapping one of two tops keeps the other where it is.
struct LayeredSwapTests {
    typealias Worn = LayeredCloset
    let generator = OutfitGenerator()
    let closet = LayeredCloset.basics + [LayeredCloset.navyTee, LayeredCloset.chambray, LayeredCloset.henley]

    @Test func swappingTheShirtPutsAnotherShirtOverTheSameTee() {
        let swaps = generator.swaps(
            replacing: Worn.blueOxford,
            in: Worn.pair,
            from: closet,
            context: Worn.day(.casual, 18)
        )
        // And the tee alone, which 18° allows. Since phase 2 the thin henley goes over the tee too.
        #expect(Set(swaps.map(\.outfit.topsAsWorn)) == [
            "Chambray shirt over White tee", "Olive henley over White tee", "White tee",
        ])
    }

    @Test func swappingTheTeePutsAnotherUnderTheShirtOrGoesWithout() {
        let swaps = generator.swaps(
            replacing: Worn.whiteTee,
            in: Worn.pair,
            from: closet,
            context: Worn.day(.casual, 18)
        )
        #expect(Set(swaps.map(\.outfit.topsAsWorn)) == ["Blue oxford shirt over Navy tee", "Blue oxford shirt"])
        #expect(swaps.allSatisfy { $0.outfit.bottom == Worn.chinos && $0.outfit.shoes == Worn.sneakers })
    }

    /// Without the tee the shirt alone must still be an outfit for the day: at 10° under a light jacket it is too cold.
    @Test func goingWithoutTheTeeIsOfferedOnlyWhenTheShirtAloneWorks() {
        let cold = Worn.day(.casual, 10)
        let withJacket = Outfit(items: Worn.pair.items + [Worn.piece("Light jacket", .outerwear, "#5B6140", warmth: 2)])
        #expect(Rules.isValid(withJacket, context: cold))
        let swaps = generator.swaps(replacing: Worn.whiteTee, in: withJacket, from: closet, context: cold)
        #expect(swaps.map(\.outfit.topsAsWorn) == ["Blue oxford shirt over Navy tee"])
    }

    /// Either top can come off: without the shirt the tee alone, on a day warm enough for it.
    @Test func swappingTheShirtAlsoOffersTheTeeAlone() {
        let warm = Worn.day(.casual, 22)
        #expect(Rules.isValid(Worn.pair, context: warm))
        let swaps = generator.swaps(replacing: Worn.blueOxford, in: Worn.pair, from: closet, context: warm)
        #expect(Set(swaps.map(\.outfit.topsAsWorn)) == ["Chambray shirt over White tee", "White tee"])
        // At 15° the tee alone is too cold, so only another shirt is offered.
        let cool = generator.swaps(
            replacing: Worn.blueOxford,
            in: Worn.pair,
            from: closet,
            context: Worn.day(.casual, 15)
        )
        #expect(cool.map(\.outfit.topsAsWorn) == ["Chambray shirt over White tee"])
    }

    @Test func swappingTheOnlyTopStillOffersEveryTop() {
        let alone = Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.sneakers])
        let swaps = generator.swaps(replacing: Worn.blueOxford, in: alone, from: closet, context: Worn.day(.casual, 20))
        #expect(Set(swaps.map(\.outfit.topsAsWorn)) == ["White tee", "Navy tee", "Chambray shirt", "Olive henley"])
    }

    @Test func swappingTheTrousersKeepsBothTops() {
        let swaps = generator.swaps(
            replacing: Worn.chinos, in: Worn.pair, from: closet + [Worn.jeans], context: Worn.day(.casual, 18)
        )
        #expect(swaps.map(\.outfit.topsAsWorn) == ["Blue oxford shirt over White tee"])
        #expect(swaps.first?.outfit.bottom == Worn.jeans)
    }
}
