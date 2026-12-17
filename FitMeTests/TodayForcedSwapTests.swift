import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// A version swapped in from "Not for today" stays where it was put, as it was judged when it went in.
@MainActor
struct TodayForcedSwapTests {
    let container = try! Persistence.makeInMemoryContainer()

    private static func piece(_ name: String, _ category: ItemCategory, _ hex: String, warmth: Int = 2) -> Item {
        Item(
            id: name, name: name, category: category, colors: [ItemColor(hex: hex)], formality: 2, warmth: warmth,
            styleTags: [.minimal]
        )
    }

    private let white = piece("White tee", .top, "#F4F4F2", warmth: 1)
    private let grey = piece("Grey tee", .top, "#8E8E8E", warmth: 1)
    private let navy = piece("Navy tee", .top, "#22304D", warmth: 1)
    private let chinos = piece("Beige chinos", .bottom, "#C9B899")
    private let sneakers = piece("White sneakers", .shoes, "#F2F2F2")

    private var closet: [Item] {
        [white, grey, navy, chinos, sneakers]
    }

    private func scored(_ top: Item) -> ScoredOutfit {
        let outfit = Outfit(items: [top, chinos, sneakers])
        return ScoredOutfit(
            outfit: outfit, breakdown: OutfitScorer().score(outfit, context: OutfitContext(occasion: .casual)),
            coldCause: nil
        )
    }

    private func swapping(for model: TodayModel, in list: TodayModel.ShownList) -> OutfitDetailView.Swapping {
        let closet = closet
        return OutfitPlanner.swapping(
            model: model, scoredFor: nil, list: list, closet: { closet }, profile: { StyleProfile() }
        )
    }

    /// A pick swapped for an outfit hidden with ✕ (so turned down) stays among the picks, and the outfit is still
    /// turned down for what's offered next.
    @Test func aPickSwappedForAHiddenOutfitStaysOnScreen() async throws {
        let (pick, hidden) = (scored(white), scored(navy))
        let other = scored(grey)
        let model = makeTodayModel(stylist: PicksByID(ids: [pick.id])) { _, _, limit, _ in
            Suggestions(outfits: limit > 5 ? [pick] : [hidden, other])
        }
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        model.dismiss(hidden, recorder: FeedbackRecorder(context: container.mainContext))
        let swapping = swapping(for: model, in: model.shownPicks)
        let row = try #require(swapping.options(white, pick.outfit).leftOut.first { $0.version.id == hidden.id })
        #expect(row.reason == .turnedDown)

        let committed = swapping.apply(pick.outfit, row.version, .replacing(white))

        #expect(committed?.id == hidden.id)
        #expect(model.stylistPicks.map(\.outfit.id) == [hidden.id])
        #expect(model.stylistPicks.first?.outfit.forcedFor == .turnedDown)
        #expect(model.dismissed.contains(hidden.id), "still turned down for the next search")
    }

    /// A pick hidden because its outfit was hidden among the suggestions, then swapped into from another pick, shows
    /// once: as the version swapped in, not also as the old card it was hidden on.
    @Test func aHiddenPickSwappedIntoShowsOnce() async throws {
        let (first, second) = (scored(white), scored(navy))
        let model = makeTodayModel(stylist: PicksByID(ids: [first.id, second.id])) { _, _, limit, _ in
            Suggestions(outfits: limit > 5 ? [first, second] : [second])
        }
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        model.dismiss(second, recorder: FeedbackRecorder(context: container.mainContext))
        try #require(model.stylistPicks.map(\.outfit.id) == [first.id])
        let swapping = swapping(for: model, in: model.shownPicks)
        let row = try #require(swapping.options(white, first.outfit).leftOut.first { $0.version.id == second.id })

        #expect(swapping.apply(first.outfit, row.version, .replacing(white))?.id == second.id)

        #expect(model.stylistPicks.map(\.outfit.id) == [second.id])
        #expect(model.stylistPicks.first?.outfit.forcedFor == .turnedDown)
    }

    /// The same for a suggestion: it stays until Today searches again.
    @Test func aSuggestionSwappedForAHiddenOutfitStaysOnScreen() async throws {
        let (kept, hidden) = (scored(white), scored(navy))
        let model = makeTodayModel { _, _, _, _ in Suggestions(outfits: [kept, hidden]) }
        await model.refresh(closet: closet, profile: StyleProfile())
        model.dismiss(hidden, recorder: FeedbackRecorder(context: container.mainContext))
        let swapping = swapping(for: model, in: model.shownSuggestions)
        let row = try #require(swapping.options(white, kept.outfit).leftOut.first { $0.version.id == hidden.id })

        #expect(swapping.apply(kept.outfit, row.version, .replacing(white))?.id == hidden.id)
        #expect(model.suggestions.map(\.id) == [hidden.id])
    }

    /// The detail shows what went in: the version judged as the closet has it now, not the tile tapped. A piece
    /// renamed since the tile was listed comes in with its new name.
    @Test func aSwapCommitsTheVersionAsJudgedNow() async throws {
        let card = scored(white)
        let model = makeTodayModel { _, _, _, _ in Suggestions(outfits: [card]) }
        await model.refresh(closet: closet, profile: StyleProfile())
        let listed = try #require(
            model.swapOptions(replacing: white, in: card.outfit, closet: closet, profile: StyleProfile())
                .offered.first { $0.outfit.contains(grey) }
        )
        var renamed = grey
        renamed.name = "Grey crew tee"
        let now = closet.map { $0.id == grey.id ? renamed : $0 }
        let swapping = OutfitPlanner.swapping(
            model: model, scoredFor: nil, list: model.shownSuggestions, closet: { now }, profile: { StyleProfile() }
        )

        let committed = try #require(swapping.apply(card.outfit, listed, .replacing(white)))

        #expect(committed.outfit.top?.name == "Grey crew tee")
        #expect(model.suggestions.first?.outfit.top?.name == "Grey crew tee")
    }

    /// Nothing offered while versions are left out isn't a closet short of clothes: no line, only "Not for today".
    @Test func theNothingElseLineIsOnlyForNoVersionsAtAll() {
        let version = scored(grey)
        let leftOut = [LeftOut(version: version, reason: .inTheLaundry)]
        #expect(SwapChoices.emptyNote(offered: [], leftOut: leftOut) == nil)
        #expect(SwapChoices.emptyNote(offered: [version], leftOut: []) == nil)
        #expect(SwapChoices.emptyNote(offered: [], leftOut: []) == "Nothing else in your closet works here today.")
    }
}

private struct PicksByID: OutfitStylist {
    let ids: [String]

    func pick(from candidates: [ScoredOutfit], context _: OutfitContext, unit _: TemperatureUnit) async throws
        -> [StylistPick] {
        ids.compactMap { id in candidates.first { $0.id == id }.map { StylistPick(outfit: $0, reason: "Chosen.") } }
    }
}
