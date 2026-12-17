import Foundation
import Testing
@testable import FitEngine

/// An extra is judged against the outfit's other pieces as the closet has them now, as a clothing swap is.
struct ExtraSwapLiveTests {
    private let generator = OutfitGenerator()
    private let day = Wardrobe.day(.casual)
    private let clothes = Wardrobe.clothes()

    /// The reason the version wearing `extra` is left out with; nil when it's offered or not listed.
    private func reason(for extra: Item, in options: SwapOptions) -> SwapReason? {
        options.leftOut.first { $0.version.outfit.extras.contains(extra) }?.reason
    }

    /// The trousers re-tagged as joggers since the outfit was shown: a belt is judged against them as the closet has
    /// them now, adding one or swapping one.
    @Test func extrasAreJudgedAgainstThePiecesAsTheClosetHasThemNow() throws {
        let bottom = try #require(clothes.items.first { $0.category == .bottom })
        var joggers = bottom
        joggers.name = "Navy joggers"
        let liveClothes = clothes.items.map { $0.id == bottom.id ? joggers : $0 }
        let belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)

        let added = generator.additionOptions(of: .belt, to: clothes, from: liveClothes + [belt], context: day)
        #expect(added.offered.isEmpty)
        #expect(reason(for: belt, in: added) == .extra(.noBeltLoops))
        #expect(added.leftOut.first?.version.outfit.bottom?.name == "Navy joggers")

        let worn = Wardrobe.extra("worn belt", .belt, Wardrobe.brown)
        let swapped = generator.swapOptions(
            replacing: worn, in: Outfit(items: clothes.items + [worn]), from: liveClothes + [worn, belt],
            context: day, rejected: []
        )
        #expect(reason(for: belt, in: swapped) == .extra(.noBeltLoops))
        #expect(swapped.offered.map(\.outfit.extras) == [[]], "only going without")
    }

    /// One filed under another category since keeps its place as it was, as the outfit's detail keeps it.
    @Test func aPieceFiledElsewhereSinceIsJudgedAsItWas() throws {
        let bottom = try #require(clothes.items.first { $0.category == .bottom })
        var refiled = bottom
        refiled.category = .top
        refiled.name = "Navy joggers"
        let belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)

        let added = generator.additionOptions(
            of: .belt, to: clothes, from: clothes.items.map { $0.id == bottom.id ? refiled : $0 } + [belt],
            context: day
        )

        #expect(added.offered.map(\.outfit.extras) == [[belt]])
        #expect(added.offered.first?.outfit.bottom == bottom)
    }

    /// Every version listed, offered or left out.
    private func versions(_ options: SwapOptions) -> [Outfit] {
        options.offered.map(\.outfit) + options.leftOut.map(\.version.outfit)
    }

    /// The belt worn went to the laundry since the outfit was shown: adding a bag, or swapping the bag worn, gives
    /// versions without it, as the detail drops it, so none goes in still wearing it with nothing said.
    @Test func anExtraSentToTheLaundrySinceIsNotKept() {
        var belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)
        let bag = Wardrobe.extra("bag", .bag, Wardrobe.brown)
        let other = Wardrobe.extra("other bag", .bag, Wardrobe.brown)
        let shown = Outfit(items: clothes.items + [belt])
        belt.isAvailable = false

        let added = generator.additionOptions(of: .bag, to: shown, from: clothes.items + [belt, bag], context: day)
        #expect(!versions(added).isEmpty)
        #expect(versions(added).allSatisfy { !$0.extras.contains { $0.id == belt.id } })

        let swapped = generator.swapOptions(
            replacing: bag, in: Outfit(items: shown.allItems + [bag]), from: clothes.items + [belt, bag, other],
            context: day, rejected: []
        )
        #expect(!versions(swapped).isEmpty)
        #expect(versions(swapped).allSatisfy { !$0.extras.contains { $0.id == belt.id } })
    }

    /// A belt swapped in anyway from the laundry (`ScoredOutfit.forcedExtras`) stays on through adding or swapping a
    /// bag: it was put on knowing.
    @Test func anExtraForcedInFromTheLaundryIsKept() {
        var belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)
        belt.isAvailable = false
        let bag = Wardrobe.extra("bag", .bag, Wardrobe.brown)
        let other = Wardrobe.extra("other bag", .bag, Wardrobe.brown)
        let shown = Outfit(items: clothes.items + [belt])

        let added = generator.additionOptions(
            of: .bag, to: shown, from: clothes.items + [belt, bag], context: day, forcedIn: [belt.id]
        )
        #expect(!versions(added).isEmpty)
        #expect(versions(added).allSatisfy { $0.extras.contains(belt) })

        let swapped = generator.swapOptions(
            replacing: bag, in: Outfit(items: shown.allItems + [bag]), from: clothes.items + [belt, bag, other],
            context: day, rejected: [], forcedIn: [belt.id]
        )
        #expect(!versions(swapped).isEmpty)
        #expect(versions(swapped).allSatisfy { $0.extras.contains(belt) })
    }
}
