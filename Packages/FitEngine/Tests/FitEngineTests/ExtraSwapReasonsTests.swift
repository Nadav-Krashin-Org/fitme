import Foundation
import Testing
@testable import FitEngine

/// "Not for today" for extras (step 3 of Nadav's "A and B"): every other extra of a kind is offered with the outfit
/// or left out with one reason, from `Finishing`'s rules: the laundry, the extra's own place at the occasion and in
/// the weather, then how it goes with these clothes.
struct ExtraSwapReasonsTests {
    private let generator = OutfitGenerator()
    private let day = Wardrobe.day(.casual)
    private let clothes = Wardrobe.clothes()

    private func unavailable(_ item: Item) -> Item {
        var item = item
        item.isAvailable = false
        return item
    }

    /// Adding an extra of `kind` to `outfit` (the clothes when not given), from `pool` only.
    private func adding(
        _ kind: ItemCategory,
        from pool: [Item],
        to outfit: Outfit? = nil,
        on context: OutfitContext? = nil
    ) -> SwapOptions {
        let outfit = outfit ?? clothes
        return generator.additionOptions(
            of: kind, to: outfit, from: outfit.allItems + pool, context: context ?? day
        )
    }

    /// The reason the version wearing `extra` is left out with; nil when it's offered or not listed.
    private func reason(for extra: Item, in options: SwapOptions) -> SwapReason? {
        options.leftOut.first { $0.version.outfit.extras.contains(extra) }?.reason
    }

    private func reasonAdding(_ extra: Item, to outfit: Outfit? = nil, on context: OutfitContext? = nil)
        -> SwapReason? {
        reason(for: extra, in: adding(extra.category, from: [extra], to: outfit, on: context))
    }

    // MARK: Swapping an extra

    @Test func aBeltInTheLaundryIsLeftOutAndCanStillBeTapped() throws {
        let worn = Wardrobe.extra("worn belt", .belt, Wardrobe.brown)
        let clean = Wardrobe.extra("clean belt", .belt, Wardrobe.brown)
        let washing = unavailable(Wardrobe.extra("washing belt", .belt, Wardrobe.brown))
        let outfit = Outfit(items: clothes.items + [worn])

        let options = generator.swapOptions(
            replacing: worn, in: outfit, from: outfit.allItems + [clean, washing], context: day, rejected: []
        )

        #expect(options.offered.map { $0.outfit.extras.map(\.id) } == [["clean belt"], []])
        let row = try #require(options.leftOut.first)
        #expect(options.leftOut.count == 1)
        #expect(row.reason == .inTheLaundry)
        #expect(row.isTappable)
        #expect(row.version.outfit.extras == [washing])
        #expect(row.version.forcedExtras == [washing.id: .inTheLaundry])
        #expect(row.version.forcedFor == nil, "the clothes' own reason is the card's, kept by the app")
    }

    /// Every extra of the kind is either offered or left out, never both, and the worn one is neither.
    @Test func eachExtraIsOfferedOrLeftOutOnce() {
        let worn = Wardrobe.extra("tote", .bag)
        let pool = [
            Wardrobe.extra("canvas", .bag),
            Wardrobe.extra("clutch", .bag, formality: 5),
            unavailable(Wardrobe.extra("washing", .bag)),
            Wardrobe.extra("gym", .bag, styles: [.sporty]),
        ]
        let outfit = Outfit(items: clothes.items + [worn])

        let options = generator.swapOptions(
            replacing: worn, in: outfit, from: outfit.allItems + pool, context: day, rejected: []
        )

        let offered = options.offered.compactMap { $0.outfit.extras.first?.id }
        let leftOut = options.leftOut.compactMap { $0.version.outfit.extras.first?.id }
        #expect(offered == ["canvas"])
        #expect(Set(leftOut) == ["clutch", "washing", "gym"])
        #expect(options.leftOut.map(\.reason.group) == options.leftOut.map(\.reason.group).sorted())
        #expect(options.offered.last?.outfit.extras.isEmpty == true, "Without it is offered last, as before")
    }

    /// The bag "Outfits with this" was asked for has no other versions: none would wear it.
    @Test func versionsThatLoseThePieceAskedForArentListed() {
        let tote = Wardrobe.extra("tote", .bag)
        let outfit = Outfit(items: clothes.items + [tote])

        let options = generator.swapOptions(
            replacing: tote, in: outfit,
            from: outfit.allItems + [Wardrobe.extra("clutch", .bag, formality: 5), Wardrobe.extra("canvas", .bag)],
            context: day, rejected: [], builtAround: tote
        )

        #expect(options.offered.isEmpty)
        #expect(options.leftOut.isEmpty)
    }

    /// An extra doesn't change the clothes, so a card too cold for the day stays so for the same reason, swapped in
    /// anyway or not.
    @Test func aForcedExtraKeepsTheCardsColdCause() throws {
        let cold = Wardrobe.day(.casual, -5)
        let worn = Wardrobe.extra("tote", .bag)
        let washing = unavailable(Wardrobe.extra("washing", .bag))
        let outfit = Outfit(items: clothes.items + [worn])

        let options = generator.swapOptions(
            replacing: worn, in: outfit, from: outfit.allItems + [washing], context: cold, rejected: [],
            coldCause: .pieceAskedFor
        )

        let row = try #require(options.leftOut.first)
        #expect(row.version.coldCause == .pieceAskedFor)
        #expect(options.offered.allSatisfy { $0.coldCause == .pieceAskedFor })
    }

    /// Turned down is about the clothes, which an extra doesn't change: what's offered stays as it was.
    @Test func turnedDownClothesDontLeaveOutAnExtra() {
        let worn = Wardrobe.extra("tote", .bag)
        let outfit = Outfit(items: clothes.items + [worn])

        let options = generator.swapOptions(
            replacing: worn, in: outfit, from: outfit.allItems + [Wardrobe.extra("canvas", .bag)], context: day,
            rejected: [outfit.id]
        )

        #expect(options.offered.count == 2)
        #expect(options.leftOut.isEmpty)
    }

    /// An extra only changes its card's extras, so it can't repeat another card; should the screen show the same
    /// clothes all the same, every version is that card again, and none can be tapped.
    @Test func theSameClothesOnScreenCantBeTapped() {
        let worn = Wardrobe.extra("tote", .bag)
        let outfit = Outfit(items: clothes.items + [worn])

        let options = generator.swapOptions(
            replacing: worn, in: outfit, from: outfit.allItems + [Wardrobe.extra("canvas", .bag)], context: day,
            rejected: [], beside: [clothes]
        )

        #expect(options.offered.isEmpty)
        #expect(options.leftOut.count == 2)
        #expect(options.leftOut.allSatisfy { $0.reason == .repeatsACard && !$0.isTappable })
    }

    // MARK: Adding an extra

    @Test func addingListsWhatDoesntSuitWithItsReason() {
        let canvas = Wardrobe.extra("canvas", .bag)
        let clutch = Wardrobe.extra("clutch", .bag, formality: 5)

        let options = adding(.bag, from: [canvas, clutch])

        #expect(options.offered.map(\.outfit.extras) == [[canvas]])
        #expect(reason(for: clutch, in: options) == .tooDressy)
        #expect(options.leftOut.first?.version.forcedExtras == [clutch.id: .tooDressy])
    }

    @Test func nothingIsAddedOfAKindAlreadyWorn() {
        let outfit = Outfit(items: clothes.items + [Wardrobe.extra("tote", .bag)])

        let options = adding(.bag, from: [Wardrobe.extra("clutch", .bag, formality: 5)], to: outfit)

        #expect(options.offered.isEmpty)
        #expect(options.leftOut.isEmpty)
    }

    // MARK: The extra's own place

    @Test func theOccasion() {
        #expect(reasonAdding(Wardrobe.extra("ring", .jewelry), on: Wardrobe.day(.sport)) == .notForTheOccasion)
        #expect(reasonAdding(Wardrobe.extra("belt", .belt, Wardrobe.brown), on: Wardrobe.day(.beach, 28))
            == .notForTheOccasion)
        #expect(reasonAdding(Wardrobe.extra("scarf", .scarf, warmth: 1), on: Wardrobe.day(.beach, 14))
            == .notForTheOccasion)
        #expect(reasonAdding(Wardrobe.extra("cap", .hat, Wardrobe.navy), on: Wardrobe.day(.work, 28))
            == .notForTheOccasion)
        #expect(reasonAdding(Wardrobe.extra("clutch", .bag, formality: 5)) == .tooDressy)
        #expect(reasonAdding(Wardrobe.extra("pouch", .bag, formality: 0), on: Wardrobe.day(.smartCasual))
            == .tooCasual)
    }

    @Test func theOccasionsStyle() {
        let gym = Wardrobe.extra("gym bag", .bag, styles: [.sporty])
        #expect(reasonAdding(gym, on: Wardrobe.day(.work)) == .notTheOccasionsStyle, "gear isn't dressed up")
        #expect(reasonAdding(gym) == .notTheOccasionsStyle, "a gym bag isn't an everyday bag")
        #expect(reasonAdding(Wardrobe.extra("dress watch", .watch), on: Wardrobe.day(.sport))
            == .notTheOccasionsStyle)
        #expect(reasonAdding(Wardrobe.extra("bucket hat", .hat), on: Wardrobe.day(.sport, 30))
            == .notTheOccasionsStyle)
    }

    @Test func theWeather() {
        var suede = Wardrobe.extra("suede bag", .bag)
        suede.fabric = .suede
        #expect(reasonAdding(suede, on: Wardrobe.day(.casual, 15, rain: 0.8)) == .notForRain)
        #expect(reasonAdding(Wardrobe.extra("cap", .hat, Wardrobe.navy), on: Wardrobe.day(.casual, 28, rain: 0.8))
            == .notForRain)
        #expect(reasonAdding(Wardrobe.extra("cap", .hat, Wardrobe.navy), on: Wardrobe.day(.casual, 19))
            == .tooCold(19))
        #expect(reasonAdding(Wardrobe.extra("beanie", .hat, Wardrobe.grey, warmth: 4), on: Wardrobe.day(.casual, 15))
            == .tooWarm(15))
        let wool = Wardrobe.extra("wool scarf", .scarf, Wardrobe.grey, warmth: 4)
        let silk = Wardrobe.extra("silk scarf", .scarf, Wardrobe.grey, warmth: 1)
        #expect(reasonAdding(wool, on: Wardrobe.day(.casual, 12)) == .tooWarm(12))
        #expect(reasonAdding(silk, on: Wardrobe.day(.casual, 4)) == .tooCold(4))
        #expect(reasonAdding(silk, on: Wardrobe.day(.casual, 22)) == .tooWarm(22))
    }

    // MARK: With these clothes

    @Test func beltLoops() {
        var joggers = makeItem("joggers", .bottom, [Wardrobe.navy], warmth: 2)
        joggers.name = "Navy joggers"
        let outfit = Outfit(items: clothes.items.map { $0.category == .bottom ? joggers : $0 })

        #expect(reasonAdding(Wardrobe.extra("belt", .belt, Wardrobe.brown), to: outfit) == .extra(.noBeltLoops))
    }

    @Test func oneBoldPatternAndOneStatementPiece() {
        let printed = Outfit(items: clothes.items.map { item in
            guard item.category == .top else { return item }
            return makeItem("printed", .top, [Wardrobe.white], pattern: .floral, warmth: 2, statement: true)
        })

        #expect(reasonAdding(Wardrobe.extra("striped", .bag, pattern: .stripe), to: printed)
            == .extra(.secondBoldPattern))
        #expect(reasonAdding(Wardrobe.extra("sculpted", .bag, statement: true), to: printed)
            == .extra(.secondStatement))
    }

    @Test func aBeltFollowsTheShoesFromSmartCasualUp() {
        let smart = Wardrobe.clothes(shoes: Wardrobe.brown, formality: 3)

        #expect(reasonAdding(
            Wardrobe.extra("black belt", .belt, Wardrobe.black),
            to: smart,
            on: Wardrobe.day(.smartCasual)
        ) == .extra(.leatherUnlikeShoes))
    }

    @Test func formalityStyleAndColorWithTheClothes() {
        let dressy = Wardrobe.clothes(formality: 4)
        #expect(reasonAdding(Wardrobe.extra("canvas", .bag, formality: 2), to: dressy, on: Wardrobe.day(.date))
            == .extra(.moreCasualThanTheClothes))
        #expect(reasonAdding(
            Wardrobe.extra("clutch", .bag, formality: 4),
            to: Wardrobe.clothes(formality: 2),
            on: Wardrobe.day(.smartCasual)
        ) == .extra(.dressierThanTheClothes))
        let sporty = Outfit(items: clothes.items.map { item in
            var item = item
            item.styleTags = [.sporty]
            return item
        })
        #expect(reasonAdding(Wardrobe.extra("lace", .bag, styles: [.romantic]), to: sporty)
            == .extra(.styleClash))
        var neutral = day
        neutral.palette = .neutral
        #expect(reasonAdding(Wardrobe.extra("red", .bag, Wardrobe.red), on: neutral) == .extra(.colorClash))
    }

    // MARK: Precedence

    @Test func theLaundryComesFirstThenTheExtrasPlaceThenTheClothes() {
        #expect(reasonAdding(unavailable(Wardrobe.extra("clutch", .bag, formality: 5))) == .inTheLaundry)
        var joggers = makeItem("joggers", .bottom, [Wardrobe.navy], warmth: 2)
        joggers.name = "Navy joggers"
        let outfit = Outfit(items: clothes.items.map { $0.category == .bottom ? joggers : $0 })
        #expect(reasonAdding(Wardrobe.extra("belt", .belt, Wardrobe.brown), to: outfit, on: Wardrobe.day(.sport))
            == .notForTheOccasion)
    }

    /// Why an extra isn't worn and whether it fits come from one look at it, so the two can't disagree.
    @Test func aMismatchIsNamedExactlyWhenTheExtraDoesntFit() {
        let closets = [ScoresWithoutBackLooksTests.demoCloset, Fixtures.closet, WomensCloset.items]
        let weathers = [
            Weather(feelsLikeC: -2, precipitationChance: 0.8), Weather(feelsLikeC: 14),
            Weather(feelsLikeC: 30),
        ]
        var checked = 0
        for closet in closets {
            let extras = closet.filter(\.category.isExtra)
            for occasion in Occasion.allCases {
                for weather in weathers {
                    let context = OutfitContext(occasion: occasion, weather: weather, date: Fixtures.startDate)
                    for card in generator.suggestions(from: closet, context: context, limit: 3).outfits {
                        for extra in extras {
                            let fit = Finishing.fit(of: extra, with: card.outfit, context: context)
                            let mismatch = Finishing.mismatch(of: extra, with: card.outfit, context: context)
                            checked += 1
                            #expect((fit == nil) == (mismatch != nil), "\(extra.id) on \(card.id)")
                        }
                    }
                }
            }
        }
        #expect(checked > 1000)
    }

    // MARK: The card

    @Test func aCardsReasonsAreItsClothesThenItsExtras() {
        let bag = Wardrobe.extra("bag", .bag)
        let belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)
        let outfit = Outfit(items: clothes.items + [belt, bag])
        let breakdown = OutfitScorer().score(outfit, context: day)
        let card = ScoredOutfit(
            outfit: outfit, breakdown: breakdown, coldCause: nil, forcedFor: .tooWarm(20),
            forcedExtras: [belt.id: .inTheLaundry, bag.id: .tooDressy]
        )

        #expect(card.forcedReasons == [.tooWarm(20), .tooDressy, .inTheLaundry], "extras in the order they're chosen")

        let sameReasons = ScoredOutfit(
            outfit: outfit, breakdown: breakdown, coldCause: nil, forcedFor: .inTheLaundry,
            forcedExtras: [belt.id: .inTheLaundry, bag.id: .inTheLaundry]
        )
        #expect(sameReasons.forcedReasons == [.inTheLaundry], "each said once")
    }

    /// Another extra in the place of a forced one takes its reason with it; the clothes' reason stays.
    @Test func anotherExtraReplacesOnlyTheReasonsOfTheExtrasItChanges() {
        let bag = Wardrobe.extra("bag", .bag)
        let belt = Wardrobe.extra("belt", .belt, Wardrobe.brown)
        let clutch = Wardrobe.extra("clutch", .bag, formality: 5)
        let breakdown = OutfitScorer().score(clothes, context: day)
        let card = ScoredOutfit(
            outfit: Outfit(items: clothes.items + [belt, bag]), breakdown: breakdown, coldCause: nil,
            forcedFor: .tooWarm(20), forcedExtras: [belt.id: .inTheLaundry]
        )

        let clutched = card.wearingExtras(of: ScoredOutfit(
            outfit: Outfit(items: clothes.items + [belt, clutch]), breakdown: breakdown, coldCause: nil,
            forcedExtras: [clutch.id: .tooDressy]
        ))
        #expect(clutched.forcedFor == .tooWarm(20))
        #expect(clutched.forcedExtras == [belt.id: .inTheLaundry, clutch.id: .tooDressy])

        let beltless = clutched.wearingExtras(of: ScoredOutfit(
            outfit: Outfit(items: clothes.items + [clutch]), breakdown: breakdown, coldCause: nil
        ))
        #expect(beltless.forcedExtras == [clutch.id: .tooDressy])
        #expect(beltless.forcedFor == .tooWarm(20))
    }
}
