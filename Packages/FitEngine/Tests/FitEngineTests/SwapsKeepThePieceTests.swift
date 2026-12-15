import Foundation
import Testing
@testable import FitEngine

/// "Outfits with this" swaps: every version offered still wears the piece the outfits were asked to include. A
/// version without it would take its card's place on a screen of outfits with that piece. The rules don't ask for
/// the piece (`Rules.violations` only judges it), so the swaps must: swapping the piece itself, going without it,
/// or refitting the extras after another swap can each lose it.
struct SwapsKeepThePieceTests {
    private static let tee = piece("tee", .top, "#F2F0EA", warmth: 1)
    private static let otherTee = piece("grey tee", .top, "#7E7C78", warmth: 1)
    private static let chinos = piece("chinos", .bottom, "#C8B89A", warmth: 2)
    private static let jeans = piece("jeans", .bottom, "#2B3A55", warmth: 3, fabric: .denim)
    /// No belt loops (`Item.takesABelt`): the belt comes off with them.
    private static let joggers = piece("grey joggers", .bottom, "#7E7C78", warmth: 2)
    private static let sneakers = piece("sneakers", .shoes, "#F2F0EA", warmth: 2)
    private static let belt = piece("brown belt", .belt, "#5A3A22", warmth: 0, fabric: .leather)
    private static let otherBelt = piece("black belt", .belt, "#1C1C1C", warmth: 0, fabric: .leather)
    private static let closet = [tee, otherTee, chinos, jeans, joggers, sneakers, belt, otherBelt]

    private let generator = OutfitGenerator()
    private let day = OutfitContext(occasion: .casual, weather: Weather(feelsLikeC: 18), date: Fixtures.startDate)
    private let belted = Outfit(items: [tee, chinos, sneakers, belt])

    /// New bottoms around a belt: only those the belt goes on. Joggers would leave it off.
    @Test func otherBottomsAroundABeltKeepIt() throws {
        let unasked = generator.swaps(replacing: Self.chinos, in: belted, from: Self.closet, context: day)
        try #require(unasked.contains { $0.outfit.bottom == Self.joggers && !$0.outfit.contains(Self.belt) })

        let around = generator.swaps(
            replacing: Self.chinos, in: belted, from: Self.closet, context: day, builtAround: Self.belt
        )
        try #require(!around.isEmpty)
        #expect(around.allSatisfy { $0.outfit.contains(Self.belt) })
        #expect(around.contains { $0.outfit.bottom == Self.jeans })
    }

    /// The belt asked for can't be swapped for another, nor left off. Without it asked for, it can be.
    @Test func theExtraAskedForIsNotSwappedOrLeftOff() throws {
        try #require(!generator.swaps(replacing: Self.belt, in: belted, from: Self.closet, context: day).isEmpty)

        let around = generator.swaps(
            replacing: Self.belt, in: belted, from: Self.closet, context: day, builtAround: Self.belt
        )
        #expect(around.isEmpty)
    }

    /// The top asked for can't be swapped for another. Without it asked for, it can be.
    @Test func theClothesAskedForAreNotSwapped() throws {
        try #require(!generator.swaps(replacing: Self.tee, in: belted, from: Self.closet, context: day).isEmpty)

        let around = generator.swaps(
            replacing: Self.tee, in: belted, from: Self.closet, context: day, builtAround: Self.tee
        )
        #expect(around.isEmpty)
    }

    /// The limit counts versions that keep the piece: one that loses it doesn't take a place.
    @Test func versionsThatLoseThePieceTakeNoPlace() throws {
        let around = generator.swaps(
            replacing: Self.chinos, in: belted, from: Self.closet, context: day, limit: 1, builtAround: Self.belt
        )
        try #require(around.count == 1)
        #expect(around[0].outfit.contains(Self.belt))
    }

    private static func piece(
        _ name: String,
        _ category: ItemCategory,
        _ hex: String,
        warmth: Int,
        fabric: Fabric = .cotton
    ) -> Item {
        Item(
            id: name,
            name: name,
            category: category,
            colors: [ItemColor(hex: hex, proportion: 1)],
            formality: 2,
            warmth: warmth,
            styleTags: [.minimal],
            fabric: fabric
        )
    }
}
