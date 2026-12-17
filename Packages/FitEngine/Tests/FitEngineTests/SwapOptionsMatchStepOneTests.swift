import Foundation
import Testing
@testable import FitEngine

/// "Not for today" must not change what a swap offers, on any card Today can show: a suggestion or a stylist's pick
/// (picked from a longer list of the same search), a stand-in, one too cold for the day, or one built around a piece
/// ("Outfits with this"). The swaps offered before reasons came
/// in (`stepOneSwaps`, copied here as it was) against `swapOptions(...).offered`, for every piece of every card, on
/// the test closets over a grid of occasions and weathers. Nothing is in the laundry, so laundry, which is now
/// looked for on every piece, plays no part.
///
/// When written (2026-12-17) it found no difference in about 23,000 cards, 3,100 of them stand-ins and 4,100 too
/// cold, on a larger grid: judging the pieces a version keeps changes nothing offered, since every card's pieces
/// were chosen from those eligible for the day it is judged for (a stand-in's as the occasion it stands in as). Only
/// a version swapped in anyway keeps a piece the day rules out, and that one already carries its reason.
struct SwapOptionsMatchStepOneTests {
    private static let weathers: [Weather] = [
        Weather(feelsLikeC: -8, precipitationChance: 0.2),
        Weather(feelsLikeC: 3, precipitationChance: 0.8),
        Weather(feelsLikeC: 18, precipitationChance: 0.1, dayRange: 15 ... 22),
        Weather(feelsLikeC: 33),
    ]

    private struct TestCloset {
        let name: String
        let items: [Item]
        let profile: StyleProfile
    }

    private static let closets: [TestCloset] = {
        let womens = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
        let bases = [
            TestCloset(name: "demo", items: ScoresWithoutBackLooksTests.demoCloset, profile: StyleProfile()),
            TestCloset(name: "fixture", items: Fixtures.closet, profile: StyleProfile()),
            TestCloset(name: "womens", items: WomensCloset.items, profile: womens),
        ]
        // Without its dressiest pieces a closet stands in for the dressy occasions, and without its layers it is too
        // cold on the cold days.
        return bases.flatMap { base in
            [
                base,
                TestCloset(
                    name: "\(base.name) without dressy", items: base.items.filter { $0.formality < 4 },
                    profile: base.profile
                ),
                TestCloset(
                    name: "\(base.name) without layers",
                    items: base.items.filter { ![.midLayer, .outerwear].contains($0.category) },
                    profile: base.profile
                ),
            ]
        }
    }()

    @Test(arguments: 0 ..< 9, Occasion.allCases)
    func swapsOfferWhatTheyDidBeforeReasons(_ closetIndex: Int, _ occasion: Occasion) {
        let tested = Self.closets[closetIndex]
        let (name, closet, profile) = (tested.name, tested.items, tested.profile)
        let generator = OutfitGenerator()
        var differences: [String] = []
        var cards = 0
        let anchors = closet.filter(\.category.isCore).enumerated().filter { $0.offset % 20 == 0 }.map(\.element)
        do {
            for weather in Self.weathers {
                var day = OutfitContext(occasion: occasion, weather: weather, date: Fixtures.startDate)
                day.profile = profile
                // "Outfits with this" on the whole closets; the ones missing pieces are there for their other cards.
                for anchor in [nil] + (name.contains("without") ? [] : anchors.map(Optional.some)) {
                    // As many as the stylist is offered to pick from; "Outfits with this" shows five.
                    let shown = generator.suggestions(
                        from: closet, context: day, limit: anchor == nil ? 12 : 5, mustInclude: anchor
                    ).outfits
                    for card in shown {
                        cards += 1
                        let context = card.standIn.map { day.dressed(as: $0) } ?? day
                        let others = shown.filter { $0.id != card.id }.map(\.outfit)
                        for piece in card.outfit.items {
                            let screen = Screen(closet: closet, context: context, asked: anchor, shown: others)
                            let before = stepOneSwaps(generator, replacing: piece, in: card, on: screen)
                                .map(\.outfit.compositionID)
                            let now = generator.swapOptions(
                                replacing: piece, in: card.outfit, from: closet, context: context,
                                rejected: profile.rejectedOutfitIDs, builtAround: anchor, coldCause: card.coldCause,
                                standIn: card.standIn, beside: others
                            ).offered.map(\.outfit.compositionID)
                            if before != now {
                                differences.append("""
                                \(name) \(occasion) \(weather.feelsLikeC)° anchor \(anchor?.id ?? "-") \
                                card \(card.id) standIn \(card.standIn.map { "\($0)" } ?? "-") \
                                cold \(card.isWarmEnough ? "no" : "yes") piece \(piece.id): \
                                lost \(Set(before).subtracting(now).sorted()) \
                                gained \(Set(now).subtracting(before).sorted())
                                """)
                            }
                        }
                    }
                }
            }
        }
        #expect(cards > 0)
        #expect(
            differences.isEmpty,
            "\(differences.count) differences:\n\(differences.prefix(40).joined(separator: "\n"))"
        )
    }

    /// The closets missing pieces are there for their stand-ins and their cards too cold for the day.
    @Test func theGridHasStandInsAndCardsTooCold() throws {
        let generator = OutfitGenerator()
        let undressy = try #require(Self.closets.first { $0.name == "demo without dressy" }?.items)
        let formal = OutfitContext(occasion: .formal, weather: Self.weathers[2], date: Fixtures.startDate)
        #expect(generator.suggestions(from: undressy, context: formal, limit: 12).outfits
            .contains { $0.standIn != nil })
        let unlayered = try #require(Self.closets.first { $0.name == "demo without layers" }?.items)
        let freezing = OutfitContext(occasion: .casual, weather: Self.weathers[0], date: Fixtures.startDate)
        #expect(generator.suggestions(from: unlayered, context: freezing, limit: 12).outfits
            .contains { !$0.isWarmEnough })
    }

    /// Where a card's swaps are judged.
    private struct Screen {
        let closet: [Item]
        let context: OutfitContext
        let asked: Item?
        let shown: [Outfit]
    }

    /// The clothes swaps as `OutfitGenerator.swaps` offered them before "Not for today" (step 1), with `isEligible`
    /// as it was then.
    private func stepOneSwaps(
        _ generator: OutfitGenerator,
        replacing piece: Item,
        in card: ScoredOutfit,
        on screen: Screen
    ) -> [ScoredOutfit] {
        let (outfit, standIn) = (card.outfit, card.standIn)
        let (closet, context, asked, shown) = (screen.closet, screen.context, screen.asked, screen.shown)
        let replacements = closet
            .filter { $0.category == piece.category && !outfit.items.contains($0) && wasEligible($0, for: context) }
            .map { Outfit(items: outfit.clothes(replacing: piece, with: $0)) }
        let isLayer = [ItemCategory.midLayer, .outerwear].contains(piece.category)
            || (outfit.innerTop != nil && piece.category == .top)
        let withoutLayer = isLayer ? [Outfit(items: outfit.clothes(replacing: piece, with: nil))] : []
        let ranked = (replacements + withoutLayer)
            .filter { context.profile?.rejects($0) != true }
            .filter { Rules.isValid($0, context: context, builtAround: asked) }
            .filter { version in
                !shown.contains { $0.id == version.id || OutfitGenerator.cannotBeShown(version, beside: $0) }
            }
            .map { ScoredOutfit(
                outfit: $0,
                breakdown: generator.scorer.score($0, context: context),
                coldCause: nil,
                standIn: standIn
            ) }
            .sorted(by: OutfitGenerator.ranking(on: context.date))
        return ranked
            .map { $0.wearing(Finishing.refit(outfit, onto: $0.outfit.items, from: closet, context: context)) }
            .filter { version in asked.map(version.outfit.contains) ?? true }
    }

    private func wasEligible(_ item: Item, for context: OutfitContext) -> Bool {
        guard Rules.isWearable(item, for: context) else { return false }
        let weather = context.dressingWeather
        let legs = weather.legsC
        switch item.category {
        case .midLayer:
            return Rules.requiresJacket(context) || (weather.allowsLayers && weather.coolestC < 22)
        case .outerwear:
            if weather.coolestC >= 22 {
                return weather.isRainy && item.waterResistant && item.warmth <= 2
            }
            return !(item.warmth >= 4 && weather.coolestC >= 16)
        case .bottom:
            let shortsFrom = context.occasion == .sport ? 14.0 : 20
            return !(item.warmth <= 1 && legs < shortsFrom) && !(item.warmth >= 4 && legs >= 24)
        case .shoes:
            return !(item.warmth <= 1 && (legs < 20 || weather.isRainy))
                && !(item.warmth >= 4 && legs >= 24 && !weather.isRainy)
        case .top:
            return !(item.warmth >= 3 && weather.warmestC >= 24)
        case .onePiece:
            return !(item.warmth >= 3 && weather.warmestC >= 27) && !(item.warmth <= 1 && legs < 15)
        case .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory:
            return false
        }
    }
}
