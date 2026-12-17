import Foundation
import Testing
@testable import FitEngine

/// A swap offers every version that passes, not the best 8 (Nadav, 2026-12-17: "Why does a swap only offer a few
/// items?"). The order stays the ranking's: best first, ties taking turns by the day.
struct SwapsShowEveryOptionTests {
    private let generator = OutfitGenerator()
    private let day = Wardrobe.day(.casual)
    private let outfit = Wardrobe.clothes()

    private static let neutrals = [Wardrobe.white, Wardrobe.grey, Wardrobe.beige, Wardrobe.black]

    /// Twelve plain tops besides the one worn: twelve versions, in the ranking's order.
    @Test func twelveOtherTopsGiveTwelveVersions() throws {
        let top = try #require(outfit.top)
        let tops = (0 ..< 12).map { makeItem("top \($0)", .top, [Self.neutrals[$0 % 4]], warmth: 2) }

        let swaps = generator.swaps(replacing: top, in: outfit, from: outfit.items + tops, context: day)

        #expect(swaps.count == 12)
        #expect(Set(swaps.compactMap(\.outfit.top)) == Set(tops))
        let ranked = swaps.sorted(by: OutfitGenerator.ranking(on: day.date))
        #expect(swaps.map(\.outfit.compositionID) == ranked.map(\.outfit.compositionID))
    }

    /// Twelve other bags than the one worn: twelve versions with another bag, then going without it.
    @Test func twelveOtherBagsGiveTwelveVersionsThenWithout() {
        let worn = Wardrobe.extra("bag", .bag)
        let bags = (0 ..< 12).map { Wardrobe.extra("bag \($0)", .bag) }
        let withBag = Outfit(items: outfit.items + [worn])

        let swaps = generator.swaps(replacing: worn, in: withBag, from: withBag.allItems + bags, context: day)

        #expect(swaps.count == 13)
        #expect(Set(swaps.dropLast().flatMap { $0.outfit.extras }) == Set(bags))
        #expect(swaps.last?.outfit.extras.isEmpty == true, "going without it comes last")
    }

    /// "Add a bag" with thirteen bags that suit: all thirteen, best fit first as before.
    @Test func everyBagThatSuitsCanBeAdded() {
        let colors = [Wardrobe.beige, Wardrobe.brown]
        let bags = (0 ..< 13).map { Wardrobe.extra("bag \($0)", .bag, colors[$0 % 2]) }

        let additions = generator.additions(of: .bag, to: outfit, from: outfit.items + bags, context: day)

        #expect(additions.count == 13)
        let byFit = Finishing.options(.bag, for: outfit, from: bags, context: day)
        #expect(additions.flatMap(\.outfit.extras) == byFit)
    }
}
