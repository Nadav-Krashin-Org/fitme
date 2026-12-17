import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// "Not for today" for extras on Today (step 3 of Nadav's "A and B"): an extra left out can be swapped in anyway,
/// and like any other extra it goes onto every card of the same clothes, with its reason.
@MainActor
struct TodayForcedExtraTests {
    private static func piece(_ name: String, _ category: ItemCategory, _ hex: String, formality: Int = 2) -> Item {
        Item(
            id: name, name: name, category: category, colors: [ItemColor(hex: hex)], formality: formality, warmth: 2,
            styleTags: [.minimal]
        )
    }

    private let white = piece("White tee", .top, "#F4F4F2")
    private let grey = piece("Grey tee", .top, "#8E8E8E")
    private let chinos = piece("Beige chinos", .bottom, "#C9B899")
    private let sneakers = piece("White sneakers", .shoes, "#F2F2F2")
    private let belt = piece("Tan belt", .belt, "#A47148")
    private let cleanBelt = piece("Cognac belt", .belt, "#8B5A2B")
    private let washingBelt: Item = {
        var belt = piece("Walnut belt", .belt, "#6B4A2E")
        belt.isAvailable = false
        return belt
    }()

    private let clutch = piece("Evening clutch", .bag, "#1A1A1A", formality: 5)

    private var closet: [Item] {
        [white, grey, chinos, sneakers, belt, cleanBelt, washingBelt, clutch]
    }

    private func scored(_ items: [Item]) -> ScoredOutfit {
        let outfit = Outfit(items: items)
        return ScoredOutfit(
            outfit: outfit, breakdown: OutfitScorer().score(outfit, context: OutfitContext(occasion: .casual)),
            coldCause: nil
        )
    }

    private func swapping(
        for model: TodayModel,
        in list: TodayModel.ShownList,
        closet: [Item]? = nil
    ) -> OutfitDetailView.Swapping {
        let closet = closet ?? self.closet
        return OutfitPlanner.swapping(
            model: model, scoredFor: nil, list: list, closet: { closet }, profile: { StyleProfile() }
        )
    }

    /// Today showing `card` among the suggestions and, of the same clothes, among the stylist's picks.
    private func pickedAndSuggested(_ card: ScoredOutfit) async -> TodayModel {
        let other = scored([grey, chinos, sneakers])
        let model = makeTodayModel(stylist: PicksByID(ids: [card.id])) { _, _, _, _ in
            Suggestions(outfits: [card, other])
        }
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        return model
    }

    private func suggestion(_ id: String, in model: TodayModel) -> ScoredOutfit? {
        model.suggestions.first { $0.id == id }
    }

    private func pick(_ id: String, in model: TodayModel) -> ScoredOutfit? {
        model.stylistPicks.first { $0.outfit.id == id }?.outfit
    }

    /// A belt in the laundry, swapped in from a pick, goes onto the suggestion of the same clothes too, with its
    /// reason on both cards; a clean belt swapped in from the suggestion clears it on both.
    @Test func aForcedExtraSpreadsAndAnOfferedOneClearsIt() async throws {
        let card = scored([white, chinos, sneakers, belt])
        let model = await pickedAndSuggested(card)
        try #require(pick(card.id, in: model) != nil)
        let picks = swapping(for: model, in: model.shownPicks)
        let row = try #require(picks.options(belt, card.outfit).leftOut
            .first { $0.version.outfit.contains(washingBelt) })
        #expect(row.reason == .inTheLaundry)

        let committed = try #require(picks.apply(card.outfit, row.version, .replacing(belt)))

        #expect(committed.forcedExtras == [washingBelt.id: .inTheLaundry])
        for forced in [suggestion(card.id, in: model), pick(card.id, in: model)] {
            #expect(forced?.outfit.extras == [washingBelt])
            #expect(forced?.forcedReasons == [.inTheLaundry])
        }

        let suggestions = swapping(for: model, in: model.shownSuggestions)
        let clean = try #require(
            suggestions.options(washingBelt, committed.outfit).offered.first { $0.outfit.contains(cleanBelt) }
        )
        #expect(suggestions.apply(committed.outfit, clean, .replacing(washingBelt)) != nil)

        for fixed in [suggestion(card.id, in: model), pick(card.id, in: model)] {
            #expect(fixed?.outfit.extras == [cleanBelt])
            #expect(fixed?.forcedReasons == [])
        }
    }

    /// The stylist's new pick of clothes already suggested wears the suggestion's extras, and with them the reason
    /// one was swapped in anyway for.
    @Test func aNewPickOfForcedClothesKeepsTheExtrasReason() async throws {
        let card = scored([white, chinos, sneakers, belt])
        let other = scored([grey, chinos, sneakers])
        let model = makeTodayModel(stylist: PicksByID(ids: [card.id])) { _, _, _, _ in
            Suggestions(outfits: [card, other])
        }
        await model.refresh(closet: closet, profile: StyleProfile())
        let list = swapping(for: model, in: model.shownSuggestions)
        let row = try #require(list.options(belt, card.outfit).leftOut
            .first { $0.version.outfit.contains(washingBelt) })
        try #require(list.apply(card.outfit, row.version, .replacing(belt)) != nil)

        await model.askStylist(closet: closet, profile: StyleProfile())

        let picked = try #require(pick(card.id, in: model))
        #expect(picked.outfit.extras == [washingBelt])
        #expect(picked.forcedReasons == [.inTheLaundry])
    }

    /// The clothes' reason is about the clothes: an extra offered or swapped in anyway doesn't change it, and a
    /// forced extra's reason is said beside it.
    @Test func theClothesReasonStaysBesideAnExtras() async throws {
        let card = ScoredOutfit(
            outfit: Outfit(items: [white, chinos, sneakers]),
            breakdown: OutfitScorer().score(
                Outfit(items: [white, chinos, sneakers]),
                context: .init(occasion: .casual)
            ),
            coldCause: nil,
            forcedFor: .tooWarm(24)
        )
        let model = makeTodayModel { _, _, _, _ in Suggestions(outfits: [card]) }
        await model.refresh(closet: closet, profile: StyleProfile())
        let list = swapping(for: model, in: model.shownSuggestions)

        let belted = try #require(list.additions(.belt, card.outfit).offered.first)
        let withBelt = try #require(list.apply(card.outfit, belted, .adding(.belt)))
        #expect(suggestion(card.id, in: model)?.forcedReasons == [.tooWarm(24)])

        let bags = list.additions(.bag, withBelt.outfit)
        #expect(bags.offered.isEmpty)
        let row = try #require(bags.leftOut.first)
        #expect(row.reason == .tooDressy)
        #expect(list.apply(withBelt.outfit, row.version, .adding(.bag)) != nil)
        #expect(suggestion(card.id, in: model)?.forcedReasons == [.tooWarm(24), .tooDressy])
    }

    /// A tap is judged again as things are now: a belt back from the laundry since it was listed, or a bag that
    /// suits since, would go in for another reason than its tile said, so nothing does.
    @Test func aTapOnAnExtraWhoseReasonChangedSwapsNothing() async throws {
        let card = scored([white, chinos, sneakers, belt])
        let model = await pickedAndSuggested(card)
        let row = try #require(
            swapping(for: model, in: model.shownSuggestions).options(belt, card.outfit).leftOut
                .first { $0.version.outfit.contains(washingBelt) }
        )
        let before = model.suggestions
        var washed = washingBelt
        washed.isAvailable = true
        let now = closet.map { $0.id == washed.id ? washed : $0 }

        let later = swapping(for: model, in: model.shownSuggestions, closet: now)
        #expect(later.apply(card.outfit, row.version, .replacing(belt)) == nil)
        #expect(model.suggestions == before)

        let bag = try #require(later.additions(.bag, card.outfit).leftOut.first)
        var everyday = clutch
        everyday.formality = 2
        let suits = swapping(
            for: model,
            in: model.shownSuggestions,
            closet: closet.map { $0 == clutch ? everyday : $0 }
        )
        #expect(suits.apply(card.outfit, bag.version, .adding(.bag)) == nil)
        #expect(model.suggestions == before)
    }

    /// Adding a bag starts from the card as the closet has it now: a belt sent to the laundry since leaves, as the
    /// open detail drops it; one the card swapped in anyway from the laundry stays, with its reason.
    @Test func addingABagKeepsOnlyABeltSwappedInFromTheLaundry() async throws {
        let card = scored([white, chinos, sneakers, belt])
        let model = makeTodayModel { _, _, _, _ in Suggestions(outfits: [card]) }
        await model.refresh(closet: closet, profile: StyleProfile())
        var sent = belt
        sent.isAvailable = false
        let since = swapping(for: model, in: model.shownSuggestions, closet: closet.map { $0 == belt ? sent : $0 })
        let bags = since.additions(.bag, card.outfit)
        let versions = bags.offered.map(\.outfit) + bags.leftOut.map(\.version.outfit)
        #expect(!versions.isEmpty)
        #expect(versions.allSatisfy { $0.extras.map(\.id) == [clutch.id] })

        let list = swapping(for: model, in: model.shownSuggestions)
        let row = try #require(list.options(belt, card.outfit).leftOut
            .first { $0.version.outfit.contains(washingBelt) })
        let forced = try #require(list.apply(card.outfit, row.version, .replacing(belt)))
        let bag = try #require(list.additions(.bag, forced.outfit).leftOut.first)
        #expect(bag.version.outfit.extras.contains(washingBelt))
        #expect(list.apply(forced.outfit, bag.version, .adding(.bag)) != nil)
        #expect(suggestion(card.id, in: model)?.forcedReasons == [.tooDressy, .inTheLaundry])
    }

    /// An extra in the laundry swapped in anyway stays in the open detail when the closet changes; one sent to the
    /// laundry since leaves, as before.
    @Test func theDetailKeepsAnExtraSwappedInFromTheLaundry() {
        let outfit = Outfit(items: [white, chinos, sneakers, washingBelt, clutch])
        var sent = clutch
        sent.isAvailable = false
        let closet = Dictionary(uniqueKeysWithValues: (closet.map { $0 == clutch ? sent : $0 }).map { ($0.id, $0) })

        let current = OutfitDetailView.current(outfit, in: closet)

        #expect(current.extras == [washingBelt])
        #expect(current.items == outfit.items)
    }

    @Test func eachExtrasReasonSaysWhy() {
        let say = { (reason: SwapReason) in reason.text(occasion: .beach, unit: .celsius) }
        #expect(say(.notForTheOccasion) == "Not worn for Beach")
        #expect(say(.extra(.noBeltLoops)) == "These bottoms take no belt")
        #expect(say(.extra(.secondBoldPattern)) == "A second bold pattern")
        #expect(say(.extra(.secondStatement)) == "A second statement piece")
        #expect(say(.extra(.leatherUnlikeShoes)) == "Not the shoes' leather")
        #expect(say(.extra(.dressierThanTheClothes)) == "Too dressy for these clothes")
        #expect(say(.extra(.moreCasualThanTheClothes)) == "Too casual for these clothes")
        #expect(say(.extra(.styleClash)) == "Not the style of these clothes")
        #expect(say(.extra(.colorClash)) == "Its colors don't go with these")
        #expect(SwapReason.notForTheOccasion.text(occasion: nil, unit: .celsius) == "Not worn for the occasion")
    }

    /// A card's lines: the clothes' reason, then each extra's, each once.
    @Test func aCardSaysEachReasonOnce() {
        let outfit = Outfit(items: [white, chinos, sneakers, washingBelt, clutch])
        let card = ScoredOutfit(
            outfit: outfit, breakdown: OutfitScorer().score(outfit, context: .init(occasion: .casual)),
            coldCause: nil, forcedFor: .inTheLaundry,
            forcedExtras: [washingBelt.id: .inTheLaundry, clutch.id: .tooDressy]
        )

        #expect(SwapReason.lines(for: card, occasion: .casual, unit: .celsius) == [
            "In the laundry",
            "Too dressy for Casual",
        ])
    }
}

private struct PicksByID: OutfitStylist {
    let ids: [String]

    func pick(from candidates: [ScoredOutfit], context _: OutfitContext, unit _: TemperatureUnit) async throws
        -> [StylistPick] {
        ids.compactMap { id in candidates.first { $0.id == id }.map { StylistPick(outfit: $0, reason: "Chosen.") } }
    }
}
