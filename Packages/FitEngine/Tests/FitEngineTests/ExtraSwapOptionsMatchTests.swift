import Foundation
import Testing
@testable import FitEngine

/// "Not for today" for extras must not change what an extra's swap or "Add a …" offers, on any card Today can show
/// (`SwapOptionsMatchStepOneTests`' grid: suggestions and the longer list picks come from, stand-ins, cards too
/// cold for the day, "Outfits with this"). What was offered before (`stepTwoExtraSwaps` and `stepTwoAdditions`,
/// copied here as they were) against `swapOptions(...).offered` and `additionOptions(...).offered`, for every extra
/// of every card and every kind it goes without.
struct ExtraSwapOptionsMatchTests {
    typealias Grid = SwapOptionsMatchStepOneTests

    @Test(arguments: 0 ..< 9, Occasion.allCases)
    func extrasOfferWhatTheyDidBeforeReasons(_ closetIndex: Int, _ occasion: Occasion) {
        let tested = Grid.closets[closetIndex]
        let (name, closet, profile) = (tested.name, tested.items, tested.profile)
        let generator = OutfitGenerator()
        var differences: [String] = []
        var compared = 0
        let anchors = closet.filter(\.category.isExtra).enumerated().filter { $0.offset % 10 == 0 }.map(\.element)
        for weather in Grid.weathers {
            var day = OutfitContext(occasion: occasion, weather: weather, date: Fixtures.startDate)
            day.profile = profile
            for anchor in [nil] + (name.contains("without") ? [] : anchors.map(Optional.some)) {
                let shown = generator.suggestions(
                    from: closet, context: day, limit: anchor == nil ? 12 : 5, mustInclude: anchor
                ).outfits
                for card in shown {
                    let context = card.standIn.map { day.dressed(as: $0) } ?? day
                    let others = shown.filter { $0.id != card.id }.map(\.outfit)
                    let label = "\(name) \(occasion) \(weather.feelsLikeC)° anchor \(anchor?.id ?? "-") card \(card.id)"
                    for extra in card.outfit.extras {
                        compared += 1
                        let before = stepTwoExtraSwaps(
                            generator, replacing: extra, in: card, closet: closet, context: context, asked: anchor
                        ).map(\.outfit.compositionID)
                        let now = generator.swapOptions(
                            replacing: extra, in: card.outfit, from: closet, context: context,
                            rejected: profile.rejectedOutfitIDs, builtAround: anchor, coldCause: card.coldCause,
                            standIn: card.standIn, beside: others
                        ).offered.map(\.outfit.compositionID)
                        if before != now {
                            differences.append("\(label) swapping \(extra.id): before \(before) now \(now)")
                        }
                    }
                    for kind in Finishing.order where !card.outfit.extras.contains(where: { $0.category == kind }) {
                        compared += 1
                        let before = stepTwoAdditions(generator, of: kind, to: card, closet: closet, context: context)
                            .map(\.outfit.compositionID)
                        let now = generator.additionOptions(
                            of: kind, to: card.outfit, from: closet, context: context, builtAround: anchor,
                            coldCause: card.coldCause, standIn: card.standIn, beside: others
                        ).offered.map(\.outfit.compositionID)
                        if before != now {
                            differences.append("\(label) adding \(kind): before \(before) now \(now)")
                        }
                    }
                }
            }
        }
        #expect(compared > 0)
        #expect(
            differences.isEmpty,
            "\(differences.count) differences:\n\(differences.prefix(40).joined(separator: "\n"))"
        )
    }

    /// An extra's swaps as `OutfitGenerator.swaps` offered them before "Not for today" for extras: the other extras
    /// of its kind that suit, best fit first, then going without it.
    private func stepTwoExtraSwaps(
        _ generator: OutfitGenerator,
        replacing piece: Item,
        in card: ScoredOutfit,
        closet: [Item],
        context: OutfitContext,
        asked: Item? = nil
    ) -> [ScoredOutfit] {
        let rest = Outfit(items: card.outfit.allItems.filter { $0 != piece })
        let others = closet.filter { $0 != piece }
        let more = stepTwoAdditions(
            generator, of: piece.category, to: ScoredOutfit(
                outfit: rest, breakdown: card.breakdown, coldCause: card.coldCause, standIn: card.standIn
            ), closet: others, context: context
        )
        let without = asWorn(generator, rest, card: card, context: context)
        return (more + [without]).filter { version in asked.map(version.outfit.contains) ?? true }
    }

    /// "Add a …" as `OutfitGenerator.additions` offered it before.
    private func stepTwoAdditions(
        _ generator: OutfitGenerator,
        of category: ItemCategory,
        to card: ScoredOutfit,
        closet: [Item],
        context: OutfitContext
    ) -> [ScoredOutfit] {
        let outfit = card.outfit
        guard !outfit.extras.contains(where: { $0.category == category }) else { return [] }
        let worn = asWorn(generator, outfit, card: card, context: context)
        return Finishing.options(category, for: outfit, from: closet, context: context)
            .map { worn.wearing(Outfit(items: outfit.allItems + [$0])) }
    }

    private func asWorn(
        _ generator: OutfitGenerator,
        _ outfit: Outfit,
        card: ScoredOutfit,
        context: OutfitContext
    ) -> ScoredOutfit {
        let isTooCold = Rules.violations(of: outfit, context: context).contains(.tooCold)
        return ScoredOutfit(
            outfit: outfit,
            breakdown: generator.scorer.score(outfit, context: context),
            coldCause: isTooCold ? card.coldCause ?? .closet : nil,
            standIn: card.standIn
        )
    }
}
