import Foundation
import Testing
@testable import FitEngine

/// Which pieces count as exercise kit and which as refined, for `OutfitScorer.mixesAthleticWithRefined`: old loose
/// sporty tags, boots, fleece, hiking trousers, suede shoes and merino.
extension StyleClashTests {
    // MARK: Old loose sporty tags don't clash

    /// Closets carry sporty tags from before the tag meant "made for exercise": an Abercrombie hoodie tagged street
    /// and sporty at the lowest dress code (the fixture's t19), a Tracksmith crewneck tagged classic and sporty
    /// (DECISIONS, 2026-12-01). Cotton isn't exercise kit, even beside wool.
    @Test func aHoodieTaggedSportyWithWoolTrousersIsNoClash() {
        let scored = Self.score(
            [Self.legacyHoodie, Self.woolTrousers, Self.whiteSneakers], Self.casual(feelsLike: 18)
        )
        #expect(scored.breakdown.clash == 1)
        #expect(scored.rating == .great, "\(scored.score)")
    }

    @Test func aCrewneckTaggedSportyOverAnOxfordIsNoClash() {
        let crewneck = Self.piece(
            "grey crewneck sweatshirt", .midLayer, ["#9A9A9A"], warmth: 2, fabric: .cotton, tags: [.classic, .sporty]
        )
        let scored = Self.score(
            [crewneck, Self.oxford, Self.woolTrousers, Self.whiteSneakers], Self.casual(feelsLike: 18)
        )
        #expect(scored.breakdown.clash == 1)
        #expect(scored.rating == .great, "\(scored.score)")
    }

    /// The coat is at formality 3: one at 4 is three steps from the hoodie, which `Rules` rejects on its own.
    @Test func aHoodieTaggedSportyUnderAWoolOvercoatIsNoClash() {
        var hoodie = Self.legacyHoodie
        hoodie.category = .midLayer
        let outfit = Outfit(items: [Self.casualWoolCoat, hoodie, Self.cottonTee, Self.jeans, Self.whiteSneakers])
        let context = Self.casual(feelsLike: 2)
        #expect(Rules.isValid(outfit, context: context))
        let scored = Self.score(outfit.items, context)
        #expect(scored.breakdown.clash == 1)
        #expect(scored.rating == .good, "\(scored.score)")
    }

    /// A fleece is tagged sporty for the outdoors, not for a run: under a wool coat it's an everyday winter outfit.
    @Test func aSportyFleeceUnderAWoolCoatIsNoClash() {
        let fleece = Self.piece(
            "grey fleece", .midLayer, ["#8A8A8A"], formality: 1, warmth: 3, fabric: .fleece, tags: [.sporty]
        )
        let outfit = Outfit(items: [Self.casualWoolCoat, fleece, Self.cottonTee, Self.jeans, Self.whiteSneakers])
        let context = Self.casual(feelsLike: 2)
        #expect(Rules.isValid(outfit, context: context))
        #expect(Self.score(outfit.items, context).breakdown.clash == 1)
    }

    /// Technical hiking trousers tagged sporty and outdoor with a flannel shirt are an ordinary outdoor look.
    @Test func technicalHikingTrousersWithAFlannelShirtAreNoClash() {
        let trousers = Self.piece(
            "technical hiking trousers", .bottom, ["#4A4F3A"], formality: 1, warmth: 2, fabric: .technical, tags: [
                .sporty,
                .outdoor,
            ]
        )
        let flannel = Self.piece(
            "red flannel shirt", .top, ["#8E2F2A", "#1F1F1F"], warmth: 2, fabric: .flannel, tags: [.outdoor]
        )
        let outfit = Outfit(items: [flannel, trousers, Self.brownBoots])
        let context = Self.casual(feelsLike: 18)
        #expect(Rules.isValid(outfit, context: context))
        let scored = Self.score(outfit.items, context)
        #expect(scored.breakdown.clash == 1, "\(scored.score)")
    }

    /// Technical jackets are still tagged sporty, but a jacket goes over anything.
    @Test func aTechnicalJacketOverWoolIsNoClash() {
        let windbreaker = Self.piece(
            "black windbreaker", .outerwear, ["#1E1E1E"], warmth: 2, fabric: .technical, tags: [.sporty, .outdoor]
        )
        let puffer = Self.piece(
            "black puffer", .outerwear, ["#1E1E1E"], formality: 1, warmth: 5, fabric: .technical, tags: [
                .sporty,
                .outdoor,
            ]
        )
        for jacket in [windbreaker, puffer] {
            let outfit = Outfit(items: [jacket, Self.oxford, Self.woolTrousers, Self.brownBoots])
            #expect(OutfitScorer.clash(outfit, context: Self.casual(feelsLike: 5)) == 1, "\(jacket.id)")
        }
    }

    // MARK: What counts as exercise kit and as refined

    /// Boots aren't exercise kit, whatever their tags: hiking boots under a wool overcoat on a cold day are a normal
    /// outfit.
    @Test func hikingBootsUnderAWoolOvercoatAreNoClash() {
        let boots = Self.piece(
            "hiking boots", .shoes, ["#5C4632"], formality: 2, warmth: 4, fabric: .leather, tags: [.sporty, .outdoor]
        )
        let overcoat = Self.piece(
            "charcoal wool overcoat", .outerwear, ["#3A3A3C"], formality: 4, warmth: 5, fabric: .wool, tags: [.classic]
        )
        let scored = Self.score([overcoat, Self.cottonTee, Self.jeans, boots], Self.casual(feelsLike: 3))
        #expect(scored.breakdown.clash == 1, "\(scored.score)")

        // Warm enough for the day with a wool sweater under the coat, and still no clash.
        let sweater = Self.piece(
            "grey wool sweater",
            .midLayer,
            ["#8A8A8A"],
            warmth: 3,
            fabric: .wool,
            tags: [.classic]
        )
        let dressed = Outfit(items: [overcoat, sweater, Self.cottonTee, Self.jeans, boots])
        #expect(Rules.isValid(dressed, context: Self.casual(feelsLike: 3)))
        #expect(OutfitScorer.clash(dressed, context: Self.casual(feelsLike: 3)) == 1)
    }

    /// Shoes count only by their dress code: suede trainers with technical joggers are a look, suede loafers aren't.
    /// A suede jacket is refined by its cloth.
    @Test func suedeShoesCountByTheirDressCode() {
        let trainers = Self.piece(
            "grey suede trainers",
            .shoes,
            ["#8C8C8C"],
            warmth: 2,
            fabric: .suede,
            tags: [.street]
        )
        let loafers = Self.piece(
            "brown suede loafers", .shoes, ["#6B4A2F"], formality: 4, warmth: 2, fabric: .suede, tags: [.classic]
        )
        let jacket = Self.piece("suede jacket", .outerwear, ["#8A6A4A"], warmth: 2, fabric: .suede, tags: [.classic])
        #expect(!OutfitScorer.mixesAthleticWithRefined([Self.cottonTee, Self.joggers, trainers]))
        #expect(OutfitScorer.mixesAthleticWithRefined([Self.cottonTee, Self.joggers, loafers]))
        #expect(OutfitScorer.mixesAthleticWithRefined([jacket, Self.cottonTee, Self.joggers, trainers]))
    }

    /// Merino running kit is still running kit: a piece made for exercise is never the refined one.
    @Test func merinoRunningKitIsNotRefined() {
        var merinoTee = Self.runningTee
        merinoTee.fabric = .wool
        #expect(!OutfitScorer.mixesAthleticWithRefined([merinoTee, Self.runningShorts, Self.limeHokas]))
    }

    /// Joggers with a cashmere knit is a way to fly; the same on an ordinary day is a clash.
    @Test func exerciseKitWithCashmereIsNoClashOnATrip() {
        let knit = Self.piece("cashmere crewneck", .top, ["#BDB3A3"], warmth: 2, fabric: .cashmere, tags: [.minimal])
        let outfit = Outfit(items: [knit, Self.joggers, Self.whiteSneakers])
        let trip = OutfitContext(occasion: .travel, weather: Weather(feelsLikeC: 18), date: Fixtures.startDate)
        #expect(OutfitScorer.clash(outfit, context: trip) == 1)
        #expect(OutfitScorer.clash(outfit, context: Self.casual(feelsLike: 18)) < 1)
    }
}
