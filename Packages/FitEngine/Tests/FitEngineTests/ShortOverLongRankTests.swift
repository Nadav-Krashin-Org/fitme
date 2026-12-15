import Foundation
import Testing
@testable import FitEngine

/// "Sometimes" (Nadav, 2026-12-15): a short sleeve over a long one never comes first in a list on a tie, and
/// capping it never leaves a list short that the closet could fill.
struct ShortOverLongRankTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset

    private func scored(_ items: [Item], _ score: Double) -> ScoredOutfit {
        let outfit = Outfit(items: items)
        var breakdown = OutfitScorer().score(outfit, context: Worn.day(.casual, 15))
        (breakdown.total, breakdown.ranked) = (score, score)
        return ScoredOutfit(outfit: outfit, breakdown: breakdown)
    }

    /// Ranked the same as an outfit of another kind, it goes after it wherever the search's order put it; it leads
    /// only when it scores strictly best.
    @Test func onATieItGoesAfterTheOthers() {
        let over = scored(Short.pair.items, 95)
        let plain = scored([Pulled.lightJacket, Worn.navyTee, Worn.jeans, Worn.loafers], 95)
        let next = scored([Pulled.lightJacket, Worn.chambray, Worn.jeans, Worn.loafers], 94)
        for ranked in [[over, plain, next], [plain, over, next]] {
            #expect(OutfitGenerator.diversified(ranked, limit: 3).map(\.id) == [plain.id, over.id, next.id])
        }
        let better = scored(Short.pair.items, 95.5)
        #expect(OutfitGenerator.diversified([better, plain, next], limit: 3).first?.id == better.id)
        // Two of another kind on a tie keep the order they came in.
        let alsoPlain = scored([Pulled.lightJacket, Worn.whiteTee, Worn.chinos, Worn.sneakers], 95)
        #expect(OutfitGenerator.diversified([alsoPlain, plain], limit: 1).first?.id == alsoPlain.id)
        #expect(OutfitGenerator.diversified([plain, alsoPlain], limit: 1).first?.id == plain.id)
    }

    /// The closet the stability tests search: at 12° and 15° a tee over the olive henley scores 100, as the navy
    /// henley with a jacket does, and on this date the tie went to the tee. The henley leads, as it did before a
    /// short sleeve over a long one was an outfit. (The tee over the henley then isn't in the five at all: it
    /// shares that outfit's jacket, jeans and shoes, and five that differ more rank close behind.)
    @Test(arguments: [Occasion.casual, .travel], [12.0, 15.0])
    func itDoesNotLeadTodayOnATie(occasion: Occasion, feelsLike: Double) {
        let context = Fixtures.context(occasion, Weather(feelsLikeC: feelsLike))
        let found = OutfitGenerator().build(
            from: ShortOverLongStabilityTests.closet, context: context, mustInclude: nil, beam: 60
        )
        let best = found.map(\.rankScore).max()
        #expect(found.contains { $0.rankScore == best && $0.outfit.layering == .shortOverLong })

        let shown = OutfitGenerator().suggest(from: ShortOverLongStabilityTests.closet, context: context)

        #expect(shown.first?.id == "o01+Navy henley+b02+s01")
        #expect(shown.count { $0.outfit.layering == .shortOverLong } <= 1)
    }

    /// Packing ranks as before: the search's own order isn't changed, only the order a list is shown in.
    @Test func theSearchItselfStillRanksATieByTheDay() {
        let context = Fixtures.context(.casual, Weather(feelsLikeC: 12))
        let found = OutfitGenerator().build(
            from: ShortOverLongStabilityTests.closet, context: context, mustInclude: nil, beam: 60
        )
        #expect(found.first?.id == "o01+Cream tee+t14+b02+s01")
        #expect(found.first?.outfit.layering == .shortOverLong)
    }

    /// Stated taste steers the search, and the search without it fills in when that shows too few. Whether it
    /// shows too few is known only after the list is chosen: here the steered search finds five outfits, two of
    /// them a tee over a long sleeve, so four are shown, and the other search has a fifth.
    @Test func aListTheCapLeftShortIsFilledFromTheSearchWithoutTaste() {
        let closet = [
            Short.graphicTee, Short.stripedTee, Short.printTee, Short.waffleHenley, Short.greyLongTee,
            Worn.chinos, Worn.jeans, Worn.sneakers, Pulled.lightJacket,
        ]
        var context = Fixtures.context(.casual, Weather(feelsLikeC: 15))
        context.profile = StyleProfile(preferences: StylePreferences(avoidedColors: [.navy]))
        let generator = OutfitGenerator(beamWidth: 3)
        let steered = generator.build(from: closet, context: context, mustInclude: nil, beam: 3)
        #expect(steered.count == 5)
        #expect(OutfitGenerator.diversified(steered, limit: 5).count == 4)

        let shown = generator.suggest(from: closet, context: context)

        #expect(shown.count == 5)
        #expect(Set(shown.map(\.id)).count == 5)
        #expect(shown.count { $0.outfit.layering == .shortOverLong } == 1)
        #expect(shown.allSatisfy { Rules.isValid($0.outfit, context: context) })
    }
}

/// The word and tag rules the first review of the pair changed.
struct ShortOverLongWordTests {
    typealias Short = ShortOverLongCloset

    private func top(_ name: String, type: String? = nil, formality: Int = 2, warmth: Int = 1) -> Item {
        Item(
            id: name, name: name, category: .top, subcategory: type, colors: [ItemColor(hex: "#111111")],
            formality: formality, warmth: warmth
        )
    }

    /// The classic is a casual graphic tee over a henley a step dressier. Elsewhere the top under is never the
    /// dressier one: a smart tee under a casual henley or shirt is still nothing.
    @Test func theLongSleeveUnderCanBeAStepDressierThanTheTee() {
        let casualTee = top("Black graphic tee", formality: 1)
        #expect(Layering.kind(outer: casualTee, inner: Short.waffleHenley) == .shortOverLong)
        #expect(Layering.kind(outer: casualTee, inner: top("Cream waffle henley", formality: 3, warmth: 2)) == nil)
        #expect(Layering
            .kind(outer: Short.graphicTee, inner: top("Cream long-sleeve tee", formality: 3)) == .shortOverLong)

        let smartTee = Short.top("White tee")
        #expect(Layering.kind(outer: top("Black henley", formality: 2, warmth: 2), inner: smartTee) == .pulledOn)
        #expect(Layering.kind(outer: top("Black henley", formality: 1, warmth: 2), inner: smartTee) == nil)
        #expect(Layering.kind(outer: top("Black oxford shirt", formality: 2, warmth: 2), inner: smartTee) == .openShirt)
        #expect(Layering.kind(outer: top("Black oxford shirt", formality: 1, warmth: 2), inner: smartTee) == nil)
    }

    /// "¾ sleeve" is three-quarter sleeves as "3/4 sleeve" is: neither short enough to go over nor long enough
    /// to go under.
    @Test(arguments: ["¾ sleeve", "¾-sleeve", "3/4 sleeve", "three-quarter sleeve"])
    func threeQuarterSleevesAreNeitherShortNorLong(sleeves: String) {
        #expect(Layering.kind(outer: top("Black \(sleeves) tee"), inner: Short.greyLongTee) == nil)
        #expect(Layering.kind(outer: Short.graphicTee, inner: top("White \(sleeves) henley", warmth: 2)) == nil)
        #expect(Layering.kind(outer: Short.graphicTee, inner: top("White \(sleeves) thermal tee", warmth: 2)) == nil)
    }

    /// A base layer goes under and never over, whatever a shop filed it as.
    @Test(arguments: [
        "Black base layer",
        "Black base layer tee",
        "Black baselayer tee",
        "Black short-sleeve base layer"
    ])
    func aBaseLayerIsNeverTheOneWornOver(name: String) {
        #expect(Layering.kind(outer: top(name, type: "t-shirt"), inner: Short.greyLongTee) == nil)
        #expect(Layering.kind(outer: top(name), inner: Short.greyLongTee) == nil)
    }
}
