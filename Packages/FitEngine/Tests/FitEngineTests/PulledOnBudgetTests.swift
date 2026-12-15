import Foundation
import Testing
@testable import FitEngine

/// The search for a tee under a pulled-on long sleeve has a budget of its own, beside the open shirt's: a closet
/// full of shirts that open still offers the henley over a tee, and the open shirts are searched as before.
struct PulledOnBudgetTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    let generator = OutfitGenerator()

    static let shirts = (10 ..< 26).map { Worn.piece("Oxford shirt \($0)", .top, "#A9C4E0", formality: 3, warmth: 2) }
    static let tees = [Worn.whiteTee, Pulled.creamTee, Worn.piece("Grey tee", .top, "#9A9A9A")]
    static let henleys = (1 ... 12).map { Worn.piece("Navy henley \($0)", .top, "#22304D", warmth: 2) }

    private func pairs(_ kind: Layering.Kind, _ tops: [Item], _ context: OutfitContext, beam: Int?) -> [[Item]] {
        generator.layeredPairs(kind, of: tops.sorted { $0.id < $1.id }, around: nil, context: context, beam: beam)
    }

    @Test func aClosetFullOfOpenShirtsStillOffersTheHenleyOverATee() {
        let closet = Self.shirts + Self.tees + [Pulled.navyHenley, Worn.chinos, Worn.jeans, Worn.sneakers]
        let cool = Worn.day(.casual, 15)
        let found = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
        #expect(found.contains { $0.outfit.layering == .pulledOn })
        // The open shirts get the pairs and the outfits they got with no henley in the closet.
        let open = { (found: [ScoredOutfit]) in
            found.filter { $0.outfit.layering == .openShirt }.map { "\($0.id) \($0.score)" }
        }
        let without = generator.build(
            from: closet.filter { $0 != Pulled.navyHenley }, context: cool, mustInclude: nil, beam: 60
        )
        #expect(!open(found).isEmpty)
        #expect(open(found) == open(without))
        let tops = closet.filter { $0.category == .top }
        #expect(pairs(.openShirt, tops, cool, beam: 60).count == 12)
        #expect(pairs(.pulledOn, tops, cool, beam: 60).map { $0.map(\.name) }.allSatisfy { $0[0] == "Navy henley" })
        #expect(pairs(.pulledOn, tops, cool, beam: 60).count == 2)
    }

    /// Fewer pulled-on pairs than open shirts are tried: a closet has a henley or two, and a dozen shirts.
    @Test func thePulledOnSearchHasASmallerBudget() {
        let budget = OutfitGenerator.budget(for: .pulledOn)
        #expect(budget.mostPairs == 4)
        #expect(budget.mostPairsUnpruned == 20)
        let cool = Worn.day(.casual, 15)
        let tops = Self.henleys + Self.tees
        #expect(pairs(.pulledOn, tops, cool, beam: 60).count == 4)
        #expect(pairs(.pulledOn, tops, cool, beam: nil).count == 20)
        #expect(pairs(.openShirt, tops, cool, beam: 60).isEmpty)

        let shoes = (1 ... 6).map { Worn.piece("Sneakers \($0)", .shoes, "#F2F2F2", warmth: 2) }
        let bottoms = (1 ... 4).map { Worn.piece("Chinos \($0)", .bottom, "#C9B899", formality: 3, warmth: 2) }
        let found = generator.build(from: tops + bottoms + shoes, context: cool, mustInclude: nil, beam: 16)
        let pulledOn = found.filter { $0.outfit.layering == .pulledOn }
        #expect(!pulledOn.isEmpty)
        #expect(pulledOn.count <= 16 / budget.beamDivisor)
    }

    /// Smart casual and the beach are for open shirts only, so no henley is looked at there.
    @Test func onlyTheKindsTheOccasionTakesAreSearched() {
        let tops = Self.henleys + Self.tees + Self.shirts
        for occasion in [Occasion.smartCasual, .beach] {
            #expect(pairs(.pulledOn, tops, Worn.day(occasion, 15), beam: 60).isEmpty)
            #expect(!pairs(.openShirt, tops, Worn.day(occasion, 15), beam: 60).isEmpty)
        }
        for kind in Layering.Kind.allCases {
            #expect(pairs(kind, tops, Worn.day(.work, 15), beam: 60).isEmpty)
        }
    }

    /// Built around a jacket, the tee has to be needed with the jacket on. Under a warmth-2 jacket at 15° a
    /// mid-weight henley needs no tee and a thin one does: the mid-weight ones must not take the few places.
    @Test func aroundAJacketOnlyPairsThatStillNeedTheTeeAreTried() {
        let cool = Worn.day(.casual, 15)
        let closet = Self.henleys + Self.tees + [Worn.henley, Worn.chinos, Worn.sneakers, Pulled.lightJacket]
        let tops = closet.filter { $0.category == .top }.sorted { $0.id < $1.id }
        let around = generator.layeredPairs(.pulledOn, of: tops, around: Pulled.lightJacket, context: cool, beam: 60)
        #expect(Set(around.map { $0[0].name }) == ["Olive henley"])
        let found = generator.build(
            from: closet, context: cool, mustInclude: Pulled.lightJacket, beam: 60, isAskedFor: true
        )
        #expect(found.contains { $0.outfit.top == Worn.henley && $0.outfit.innerTop != nil })
        #expect(found.allSatisfy { Rules.isValid($0.outfit, context: cool, builtAround: Pulled.lightJacket) })
        // With no jacket asked for, the mid-weight henleys are tried too: alone over a tee they are right for 15°.
        let free = generator.layeredPairs(.pulledOn, of: tops, around: nil, context: cool, beam: 60)
        #expect(free.contains { $0[0].warmth == 2 })
    }

    /// The two tops stay on through the afternoon, a step cooler than an open shirt would have to be: on a day
    /// from 13° to 23° a mid-weight henley over a tee is needed in the morning and still not tried.
    @Test func theSearchLeavesOutAPairTooWarmForTheAfternoon() {
        let swing = OutfitContext(
            occasion: .casual, weather: Weather(feelsLikeC: 15, dayRange: 13 ... 23), date: Worn.date
        )
        let tops = [Pulled.navyHenley, Worn.henley, Worn.whiteTee]
        #expect(!Layering.suits(outer: Pulled.navyHenley, inner: Worn.whiteTee, context: swing))
        #expect(pairs(.pulledOn, tops, swing, beam: 60).map { $0.map(\.name) } == [["Olive henley", "White tee"]])
        #expect(pairs(.pulledOn, tops, swing, beam: nil).map { $0.map(\.name) } == [["Olive henley", "White tee"]])
        // An open shirt as warm keeps its own rule: 3 together is within what 23° takes.
        #expect(Layering.suits(outer: Worn.blueOxford, inner: Worn.whiteTee, context: swing))
    }
}
