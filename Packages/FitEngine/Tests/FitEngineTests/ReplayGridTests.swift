import Foundation
import Testing
@testable import FitEngine

/// Closets planted to make the replay grid report each kind of finding, and outfits it must not report.
struct ReplayGridTests {
    private static let tee = piece("white tee", .top, warmth: 1)
    private static let jeans = piece("jeans", .bottom, warmth: 3, fabric: .denim)
    private static let chinos = piece("chinos", .bottom, warmth: 2)
    private static let shorts = piece("shorts", .bottom, warmth: 1)
    private static let sneakers = piece("sneakers", .shoes, warmth: 2, fabric: .leather)
    private static let boots = piece("boots", .shoes, warmth: 4, fabric: .leather)
    private static let fleece = piece("fleece", .midLayer, warmth: 4, fabric: .fleece)
    private static let jacket = piece("field jacket", .outerwear, warmth: 3)
    private static let puffer = piece("puffer", .outerwear, warmth: 5, fabric: .technical)

    private static func piece(
        _ name: String,
        _ category: ItemCategory,
        warmth: Int,
        fabric: Fabric = .cotton
    ) -> Item {
        Item(
            id: name,
            name: name,
            category: category,
            colors: [ItemColor(hex: "#2B3A55", proportion: 1)],
            formality: 2,
            warmth: warmth,
            styleTags: [.minimal],
            fabric: fabric
        )
    }

    private static func run(_ closet: [Item], profile: StyleProfile = StyleProfile()) -> ReplayGrid.Result {
        ReplayGrid.run(closet: closet, profile: profile, date: Fixtures.startDate)
    }

    private static func findings(
        _ kind: ReplayGrid.FindingKind,
        in result: ReplayGrid.Result,
        _ feelsLike: Double,
        _ occasion: Occasion = .casual,
        isRainy: Bool = false
    ) -> [ReplayGrid.Finding] {
        result.findings.filter {
            $0.kind == kind && $0.day.piece == nil && $0.day.occasion == occasion
                && $0.day.feelsLikeC == feelsLike && $0.day.isRainy == isRainy
        }
    }

    @Test func aClosetWithNothingToWearBelowTheWaistHasNoOutfit() {
        let result = Self.run([Self.tee, Self.sneakers])
        let none = Self.findings(.noOutfit, in: result, 18)
        #expect(none.count == 1)
        #expect(none.first?.pieces == [])
    }

    @Test func aClosetWithoutACoatFallsBackOnAColdDay() {
        let result = Self.run([Self.tee, Self.jeans, Self.sneakers])
        let cold = Self.findings(.coldFallback, in: result, 3)
        #expect(cold.count == 1)
        #expect(cold.first?.pieces.sorted() == ["jeans", "sneakers", "white tee"])
        #expect(Self.findings(.coldFallback, in: result, 25).isEmpty)
    }

    /// The chinos lead a hot casual day though an outfit with the shorts is right for it. Tested on the detector:
    /// the search itself puts the shorts first.
    @Test func longTrousersLeadingAHotDayWithAShortsOutfitAreFound() {
        let closet = [Self.tee, Self.chinos, Self.shorts, Self.sneakers]
        let found = Self.trouserFindings(on: Self.hotDay(32), closet: closet)
        #expect(found.count == 1)
        #expect(found.first?.pieces.contains("chinos") == true)
        // Not on a day long trousers are right, nor on a cooler one.
        #expect(Self.trouserFindings(on: Self.hotDay(32, .work), closet: closet).isEmpty)
        #expect(Self.trouserFindings(on: Self.hotDay(25), closet: closet).isEmpty)
    }

    /// The only outfit with the shorts was hidden with ✕: the chinos leading is the person's choice.
    @Test func longTrousersLeadingWhenTheShortsOutfitWasHiddenAreNotFound() {
        let hidden = Outfit(items: [Self.tee, Self.shorts, Self.sneakers]).id
        let result = Self.run(
            [Self.tee, Self.chinos, Self.shorts, Self.sneakers],
            profile: StyleProfile(rejectedOutfitIDs: [hidden])
        )
        #expect(result.days.contains { $0.day.feelsLikeC == 32 && $0.outfits.first?.outfit.bottom == Self.chinos })
        #expect(Self.findings(.longTrousersInHeat, in: result, 32).isEmpty)
    }

    /// The heat is judged as the scorer judges it: someone who runs very warm dresses 25° as 31°, and someone who
    /// runs very cold dresses 32° as 26°.
    @Test func longTrousersAreJudgedByTheTemperatureAsFelt() {
        let closet = [Self.tee, Self.chinos, Self.shorts, Self.sneakers]
        let warm = StyleProfile(temperatureFeel: .runsVeryWarm)
        let cold = StyleProfile(temperatureFeel: .runsVeryCold)
        #expect(Self.trouserFindings(on: Self.hotDay(25), closet: closet, profile: warm).count == 1)
        #expect(Self.trouserFindings(on: Self.hotDay(32), closet: closet, profile: cold).isEmpty)
    }

    /// A hot run or hike the closet can't dress is offered casual outfits in its place, and they are judged as the
    /// casual outfits they are: chinos leading one, with shorts to be had, are found. Not around a piece, which
    /// chooses the bottoms.
    @Test func longTrousersLeadingCasualStandInsOnAHotDayAreFound() {
        let closet = [Self.tee, Self.chinos, Self.shorts, Self.sneakers]
        for occasion in [Occasion.sport, .hike] {
            let found = Self.trouserFindings(on: Self.hotDay(32, occasion), closet: closet, standIn: .casual)
            #expect(found.count == 1, "\(occasion)")
            #expect(found.first?.pieces.contains("chinos") == true, "\(occasion)")
        }
        let aroundTheTee = ReplayGrid.Day(occasion: .sport, feelsLikeC: 32, isRainy: false, piece: Self.tee)
        #expect(Self.trouserFindings(on: aroundTheTee, closet: closet, standIn: .casual).isEmpty)
    }

    private static func hotDay(_ feelsLike: Double, _ occasion: Occasion = .casual) -> ReplayGrid.Day {
        ReplayGrid.Day(occasion: occasion, feelsLikeC: feelsLike, isRainy: false, piece: nil)
    }

    /// The detector's long-trousers findings for the tee and chinos leading `day`, as a stand-in when `standIn` is
    /// given.
    private static func trouserFindings(
        on day: ReplayGrid.Day,
        closet: [Item],
        profile: StyleProfile = StyleProfile(),
        standIn: Occasion? = nil
    ) -> [ReplayGrid.Finding] {
        let context = day.context(profile: profile, date: Fixtures.startDate)
        let chinos = Outfit(items: [tee, chinos, sneakers])
        let offered = ScoredOutfit(
            outfit: chinos,
            breakdown: OutfitScorer().score(chinos, context: standIn.map(context.dressed(as:)) ?? context),
            coldCause: nil,
            standIn: standIn
        )
        return ReplayGrid.findings(on: day, offered: [offered], context: context, closet: closet)
            .filter { $0.kind == .longTrousersInHeat }
    }

    @Test func longTrousersWithNoShortsInTheClosetAreNotFound() {
        let result = Self.run([Self.tee, Self.chinos, Self.sneakers])
        #expect(Self.findings(.longTrousersInHeat, in: result, 32).isEmpty)
    }

    /// At 9° the fleece over the tee (5) is within a step of the day alone, and the jacket goes over it: the version
    /// without it, offered, is found. Since 2026-12-18 Today doesn't offer it beside the jacket over it
    /// (`OutfitGenerator.withJacketsWorn`), so the replay of the closet finds nothing; the outfit is offered here.
    @Test func aMidLayerWithoutTheJacketTheClosetHasIsFound() {
        let closet = [Self.tee, Self.jeans, Self.boots, Self.fleece, Self.jacket]
        #expect(Self.findings(.noJacketOverMidLayer, in: Self.run(closet), 9).isEmpty)
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 9, isRainy: false, piece: nil)
        let context = day.context(profile: StyleProfile(), date: Fixtures.startDate)
        let alone = Outfit(items: [Self.tee, Self.jeans, Self.boots, Self.fleece])
        let offered = ScoredOutfit(outfit: alone, breakdown: OutfitScorer().score(alone, context: context))
        let bare = ReplayGrid.findings(on: day, offered: [offered], context: context, closet: closet)
            .filter { $0.kind == .noJacketOverMidLayer }
        #expect(bare.count == 1)
        #expect(bare.first?.pieces.contains("fleece") == true)
        #expect(bare.first?.pieces.contains("field jacket") == false)
    }

    /// The person hid the outfit with the jacket over the fleece: going without it is their choice.
    @Test func aMidLayerWithoutAJacketThePersonHidIsNotFound() {
        let hidden = Outfit(items: [Self.jacket, Self.fleece, Self.tee, Self.jeans, Self.boots])
        let result = Self.run(
            [Self.tee, Self.jeans, Self.boots, Self.fleece, Self.jacket],
            profile: StyleProfile(rejectedOutfitIDs: [hidden.id])
        )
        #expect(Self.findings(.noJacketOverMidLayer, in: result, 9).isEmpty)
    }

    /// Someone who runs warm feels 9° as 12°, where the fleece alone is warm enough and a jacket over it would be a
    /// layer the day doesn't need.
    @Test func aMidLayerAloneWhereAJacketWouldBeALayerTooManyIsNotFound() {
        let result = Self.run(
            [Self.tee, Self.jeans, Self.boots, Self.fleece, Self.jacket],
            profile: StyleProfile(temperatureFeel: .runsWarm)
        )
        let alone = result.days.first { $0.day.piece == nil && $0.day.occasion == .casual && $0.day.feelsLikeC == 9 }
        #expect(alone?.outfits.contains { $0.outfit.midLayer != nil && $0.outfit.outerwear == nil } == true)
        #expect(Self.findings(.noJacketOverMidLayer, in: result, 9).isEmpty)
    }

    /// The cold is judged as the person feels it: someone who runs very cold dresses 14° as 8°, where the fleece
    /// alone is warm enough and the jacket goes over it.
    @Test func aMidLayerWithoutAJacketIsJudgedByTheTemperatureAsFelt() {
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 14, isRainy: false, piece: nil)
        let context = day.context(profile: StyleProfile(temperatureFeel: .runsVeryCold), date: Fixtures.startDate)
        let alone = Outfit(items: [Self.fleece, Self.tee, Self.jeans, Self.boots])
        #expect(Rules.isValid(alone, context: context))
        let offered = ScoredOutfit(outfit: alone, breakdown: OutfitScorer().score(alone, context: context))
        let closet = [Self.tee, Self.jeans, Self.boots, Self.fleece, Self.jacket]
        let found = ReplayGrid.findings(on: day, offered: [offered], context: context, closet: closet)
        #expect(found.map(\.kind) == [.noJacketOverMidLayer])
    }

    @Test func aMidLayerWithNoJacketInTheClosetIsNotFound() {
        let result = Self.run([Self.tee, Self.jeans, Self.boots, Self.fleece])
        #expect(result.findings.allSatisfy { $0.kind != .noJacketOverMidLayer })
    }

    /// The scorer keeps a clash below great unless the person's own liking lifts it; an outfit rated great with
    /// one is reported for reading.
    @Test func aGreatOutfitWithAStyleClashIsFound() {
        let context = StyleClashTests.casual(feelsLike: 14)
        let clashing = StyleClashTests.score(
            [
                StyleClashTests.varsity([.street, .preppy]),
                StyleClashTests.linenShirt,
                StyleClashTests.chinos,
                StyleClashTests.whiteSneakers,
            ],
            context
        )
        #expect(clashing.breakdown.clash < 1)
        var lifted = clashing.breakdown
        lifted.total = 95
        let great = ScoredOutfit(outfit: clashing.outfit, breakdown: lifted, coldCause: nil)
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 14, isRainy: false, piece: nil)

        let found = ReplayGrid.findings(on: day, offered: [great], context: context, closet: great.outfit.items)
        #expect(found.map(\.kind).contains(.greatClash))
        let asScored = ReplayGrid.findings(on: day, offered: [clashing], context: context, closet: great.outfit.items)
        #expect(!asScored.map(\.kind).contains(.greatClash))
    }

    @Test func anOutfitTheRulesRejectIsFound() {
        let day = ReplayGrid.Day(occasion: .casual, feelsLikeC: 32, isRainy: false, piece: nil)
        let context = day.context(profile: StyleProfile(), date: Fixtures.startDate)
        let pufferInTheHeat = Outfit(items: [Self.puffer, Self.tee, Self.shorts, Self.sneakers])
        let offered = ScoredOutfit(
            outfit: pufferInTheHeat,
            breakdown: OutfitScorer().score(pufferInTheHeat, context: context)
        )

        let found = ReplayGrid.findings(on: day, offered: [offered], context: context, closet: pufferInTheHeat.items)
        #expect(found.map(\.kind).contains(.brokenRule))
    }

    /// The warmest outfits offered on a day nothing is warm enough are too cold by design: that is the cold
    /// fallback, not a broken rule.
    @Test func theColdFallbackIsNotABrokenRule() {
        let result = Self.run([Self.tee, Self.jeans, Self.sneakers])
        #expect(!Self.findings(.coldFallback, in: result, 3).isEmpty)
        #expect(result.findings.allSatisfy { $0.kind != .brokenRule })
    }

    /// How often two tops are among the outfits shown, and how often they lead: counted for the report.
    @Test func theDaysThatShowTwoTopsAreCounted() {
        let closet = LayeredCloset.basics + [LayeredCloset.navyTee, LayeredCloset.chambray, LayeredCloset.jeans]
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: LayeredCloset.date)
        let shown = result.days.count { $0.outfits.contains { $0.outfit.innerTop != nil } }
        let led = result.days.count { $0.outfits.first?.outfit.innerTop != nil }
        #expect(shown > 0)
        #expect(result.daysShowingTwoTops == shown)
        #expect(result.daysLedByTwoTops == led)
        #expect(result.daysLedByTwoTops <= result.daysShowingTwoTops)

        let none = ReplayGrid.run(
            closet: [Self.tee, Self.chinos, Self.sneakers],
            profile: StyleProfile(),
            date: LayeredCloset.date
        )
        #expect(none.daysShowingTwoTops == 0)
        #expect(none.daysLedByTwoTops == 0)
    }

    /// The two ways of wearing two tops are counted apart: an open shirt over a tee, and a tee under a pulled-on
    /// long sleeve.
    @Test func twoTopsAreCountedByHowTheyAreWorn() {
        let closet = LayeredCloset.basics
            + [PulledOnCloset.navyHenley, LayeredCloset.jeans, LayeredCloset.jacket, PulledOnCloset.windbreaker]
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: LayeredCloset.date)
        let shown = { (kind: Layering.Kind) in
            result.days.count { $0.outfits.contains { $0.outfit.layering == kind } }
        }
        #expect(shown(.openShirt) > 0)
        #expect(shown(.pulledOn) > 0)
        #expect(result.daysShowing(.openShirt) == shown(.openShirt))
        #expect(result.daysShowing(.pulledOn) == shown(.pulledOn))
        #expect(result.daysShowing(.openShirt) + result.daysShowing(.pulledOn) >= result.daysShowingTwoTops)
        #expect(Layering.Kind.allCases.map(result.daysLed(by:)).reduce(0, +) == result.daysLedByTwoTops)
        #expect(result.daysLed(by: .pulledOn) <= result.daysShowing(.pulledOn))
    }

    /// The third way, a short sleeve over a long one, is counted too. It is worn below 18° only, so the grid's
    /// 15° day is where it shows: without that day the count would be of nothing. It is worn on a casual day or a
    /// travel day, as the outfit was found: a day this closet can't dress (a date, Formal) shows the closest
    /// outfits it makes, found as a casual day (`ScoredOutfit.standIn`).
    @Test func aShortSleeveOverALongOneIsCounted() {
        let closet = [
            ShortOverLongCloset.graphicTee, ShortOverLongCloset.waffleHenley, LayeredCloset.chinos,
            LayeredCloset.sneakers,
        ]
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: LayeredCloset.date)
        let shown = result.days.filter { $0.outfits.contains { $0.outfit.layering == .shortOverLong } }
        #expect(shown.contains { $0.day.occasion == .casual && $0.day.feelsLikeC == 15 && !$0.day.isRainy })
        #expect(shown.allSatisfy { row in
            row.day.feelsLikeC < 18 && row.outfits
                .allSatisfy { [.casual, .travel].contains($0.standIn ?? row.day.occasion) }
        })
        #expect(result.daysShowing(.shortOverLong) == shown.count)
        #expect(result.daysLed(by: .shortOverLong) > 0)
        #expect(result.daysLed(by: .shortOverLong) <= shown.count)
        #expect(result.daysShowing(.openShirt) == 0)
        #expect(result.daysShowing(.pulledOn) == 0)
        #expect(result.daysShowingTwoTops == shown.count)
        #expect(result.findings.allSatisfy { $0.kind != .brokenRule })
    }

    @Test func theSameClosetGivesTheSameFindings() {
        let closet = [Self.tee, Self.jeans, Self.chinos, Self.shorts, Self.sneakers, Self.boots, Self.fleece]
        #expect(Self.run(closet).findings == Self.run(closet.reversed()).findings)
    }
}
