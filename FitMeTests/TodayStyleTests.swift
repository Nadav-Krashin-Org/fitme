import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// Today while taste is being corrected elsewhere: searches that finish late, stylist answers that arrive late, and
/// an Undo that outlives what it undoes (Codex review, 2026-12-03).
@MainActor
struct TodayStyleTests {
    let container = try! Persistence.makeInMemoryContainer()
    let closet = try! DemoCloset.items()

    /// Answers only when released, so a test can change Today while the stylist is still thinking.
    private final class GatedStylist: OutfitStylist, @unchecked Sendable {
        let asked = AsyncStream<Void>.makeStream()
        let released = AsyncStream<Void>.makeStream()

        func pick(
            from candidates: [ScoredOutfit],
            context _: OutfitContext,
            unit _: TemperatureUnit
        ) async throws -> [StylistPick] {
            asked.continuation.yield()
            for await _ in released.stream {
                break
            }
            return candidates.prefix(1).map { StylistPick(outfit: $0, reason: "Works.") }
        }
    }

    /// The search for suggestions starts with the profile as it was. An outfit hidden while it runs stays hidden
    /// when it finishes.
    @Test func anOutfitHiddenWhileSuggestionsLoadStaysHidden() async throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)

        let search = Task { [closet, profile = recorder.profile()] in
            await model.refresh(closet: closet, profile: profile)
        }
        model.dismiss(hidden, recorder: recorder)
        await search.value

        #expect(!model.suggestions.contains { $0.id == hidden.id })
    }

    /// Two searches overlap and the older one finishes last: the newer one's suggestions stay.
    @Test func theSearchThatStartedLastIsTheOneShown() async {
        let gate = GatedSearch()
        let model = makeTodayModel(search: gate.search)
        let few = closet.filter { ["t07", "b04", "s03"].contains($0.id) }
        #expect(few.count == 3)
        gate.hold()

        let older = Task { [closet] in await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        let newer = Task { await model.refresh(closet: few, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 2 }
        gate.release(1)
        await newer.value
        gate.release(0)
        await older.value

        #expect(model.suggestions.map(\.id) == ["t07+b04+s03"])
    }

    /// The occasion changes and the new search is still out: the outfits on screen are the casual ones, and one
    /// opened now is explained as a casual outfit, not by the occasion the controls show.
    @Test func outfitsStillOnScreenKeepTheDayTheyWereSuggestedFor() async {
        let gate = GatedSearch()
        let model = makeTodayModel(search: gate.search)
        await model.refresh(closet: closet, profile: StyleProfile())
        #expect(model.suggestedFor?.occasion == .casual)
        let shown = model.suggestions.map(\.id)
        gate.hold()

        model.occasion = .work
        let search = Task { [closet] in await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        #expect(model.suggestions.map(\.id) == shown)
        #expect(model.suggestedFor?.occasion == .casual)

        gate.release(0)
        await search.value
        #expect(model.suggestedFor?.occasion == .work)
    }

    /// The stylist is asked on a casual day, then the occasion changes: its picks stay casual ones. And a swap in an
    /// outfit's detail is scored for the day the outfit was suggested for, not for the controls as they are now.
    @Test func picksAndSwapsKeepTheDayTheirOutfitWasScoredFor() async throws {
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        let day = try #require(model.suggestedFor)
        let outfit = try #require(model.suggestions.first?.outfit)
        let shoes = try #require(outfit.shoes)

        model.occasion = .work
        model.feelsLikeC = 2
        #expect(model.pickedFor?.occasion == .casual)
        let swaps = model.swaps(replacing: shoes, in: outfit, closet: closet, profile: StyleProfile(), scoredFor: day)
        #expect(!swaps.isEmpty)
        #expect(swaps == OutfitGenerator().swaps(replacing: shoes, in: outfit, from: closet, context: day))
        #expect(swaps != model.swaps(replacing: shoes, in: outfit, closet: closet, profile: StyleProfile()))
    }

    /// Hide an outfit, change the day (a new search starts, with the outfit still hidden), and tap Undo before that
    /// search is back. The outfit stays: not when the search under way arrives, and not after the one Undo started.
    @Test func anUndoWhileSuggestionsLoadIsKept() async throws {
        let gate = GatedSearch()
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel(search: gate.search)
        await model.refresh(closet: closet, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)
        model.dismiss(hidden, recorder: recorder)
        let undo = try #require(model.toast?.undo)
        gate.hold()

        let underWay = Task { [closet, profile = recorder.profile()] in
            await model.refresh(closet: closet, profile: profile)
        }
        await waitUntil { gate.arrived == 1 }
        undo()
        await waitUntil { gate.arrived == 2 }
        gate.release(0)
        await underWay.value
        #expect(model.suggestions.contains { $0.id == hidden.id }, "the search from before the Undo is not shown")

        gate.release(1)
        await model.refreshAfterUndo?.value
        #expect(model.suggestions.contains { $0.id == hidden.id })
    }

    /// The stylist is asked, then the suggestions change under it (a color was avoided on Your style): its answer
    /// was about the old ones and isn't shown.
    @Test func aStylistAnswerFromBeforeARefreshIsNotShown() async {
        let stylist = GatedStylist()
        let model = TodayModel(
            generator: OutfitGenerator(),
            weatherService: FakeWeather(),
            stylist: stylist,
            calendar: FakeCalendar(),
            units: fixedTemperatureUnit(.celsius)
        )
        await model.refresh(closet: closet, profile: StyleProfile())

        let asking = Task { [closet] in await model.askStylist(closet: closet, profile: StyleProfile()) }
        for await _ in stylist.asked.stream {
            break
        }
        await model.refresh(
            closet: closet,
            profile: StyleProfile(preferences: StylePreferences(avoidedColors: [.navy]))
        )
        stylist.released.continuation.yield()
        await asking.value

        #expect(model.stylist == .idle)
        #expect(model.stylistPicks.isEmpty)
    }

    /// Hide an outfit, bring it back on Your style while the toast still offers Undo, then tap Undo: the outfit is
    /// already back, so nothing is added twice and no liking is learned from it.
    @Test func undoAfterABringBackChangesNothing() async throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)
        model.dismiss(hidden, recorder: recorder)
        let undo = try #require(model.toast?.undo)

        recorder.bringBack(hiddenAs: hidden.id)
        let broughtBack = recorder.profile()
        undo()

        #expect(recorder.profile() == broughtBack)
        #expect(model.suggestions.count { $0.id == hidden.id } <= 1)
    }

    /// The same, with the outfit hidden again elsewhere (from "Outfits with this") before the old Undo is tapped:
    /// the old Undo belongs to the first hide and leaves the second alone.
    @Test func anOldUndoLeavesANewerHideOfTheSameOutfitAlone() async throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)
        model.dismiss(hidden, recorder: recorder)
        let undo = try #require(model.toast?.undo)

        recorder.bringBack(hiddenAs: hidden.id)
        recorder.record(.disliked, for: hidden.outfit)
        let hiddenAgain = recorder.profile()
        undo()

        #expect(recorder.profile() == hiddenAgain)
        #expect(recorder.profile().rejects(hidden.outfit))
        #expect(!model.suggestions.contains { $0.id == hidden.id })
    }

    /// The stylist is asked while a refresh of the suggestions is still out, and a pick is opened. When the refresh
    /// lands, the pick is still on screen (it was asked for after the refresh began), so its detail still swaps.
    @Test func aPickOpenedWhileTheSuggestionsRefreshStillSwapsAfter() async throws {
        let gate = GatedSearch()
        let model = makeTodayModel(search: gate.search)
        await model.refresh(closet: closet, profile: StyleProfile())
        gate.hold()

        let refresh = Task { [closet] in await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        let asking = Task { [closet] in await model.askStylist(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 2 }
        gate.release(1)
        await asking.value
        let pick = try #require(model.stylistPicks.first)
        let opened = model.shownPicks
        try #require(model.isShown(pick.outfit.outfit, in: opened))

        gate.release(0)
        await refresh.value

        try #require(model.stylistPicks.contains { $0.outfit.id == pick.outfit.id })
        #expect(model.isShown(pick.outfit.outfit, in: opened))
    }

    /// A refresh clears the stylist's picks. A pick's detail left open then swaps nowhere, even when the new
    /// suggestions show the same clothes: they're another list.
    @Test func aPicksDetailSwapsNothingOnceThePicksAreGone() async throws {
        let model = makeTodayModel(stylist: FakeStylist(picksBest: true))
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        let pick = try #require(model.stylistPicks.first).outfit
        let opened = model.shownPicks
        let top = try #require(pick.outfit.top)
        let version = try #require(
            model.swaps(replacing: top, in: pick.outfit, closet: closet, profile: StyleProfile()).first
        )

        await model.refresh(closet: closet, profile: StyleProfile())
        try #require(model.stylistPicks.isEmpty)
        try #require(model.suggestions.contains { $0.id == pick.id })
        let suggestions = model.suggestions

        #expect(!model.isShown(pick.outfit, in: opened))
        model.replace(pick.outfit, with: version, in: opened)
        #expect(model.suggestions == suggestions)
    }

    /// A pick and a suggestion of the same clothes. Extras changed in the pick's detail are worn by both cards, as
    /// before. A piece swapped in the pick's detail changes the pick, not the suggestion, and one swapped in the
    /// suggestion's detail changes the suggestion, not the pick.
    @Test func aSwapGoesToTheListItsDetailWasOpenedOn() async throws {
        let model = makeTodayModel(stylist: FakeStylist(picksBest: true))
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        let pick = try #require(model.stylistPicks.first).outfit
        try #require(model.suggestions.first?.id == pick.id)

        let extra = try #require(pick.outfit.extras.first)
        let without = try #require(
            model.swaps(replacing: extra, in: pick.outfit, closet: closet, profile: StyleProfile()).last
        )
        try #require(without.id == pick.id && !without.outfit.contains(extra))
        model.replace(pick.outfit, with: without, in: model.shownPicks)
        #expect(model.stylistPicks.first?.outfit.outfit.allItems == without.outfit.allItems)
        #expect(model.stylistPicks.first?.reason == "Works.")
        #expect(model.suggestions.first?.outfit.allItems == without.outfit.allItems)

        let top = try #require(pick.outfit.top)
        let versions = model.swaps(replacing: top, in: without.outfit, closet: closet, profile: StyleProfile())
        try #require(versions.count >= 2)
        model.replace(without.outfit, with: versions[0], in: model.shownPicks)
        #expect(model.stylistPicks.first?.outfit.id == versions[0].id)
        #expect(model.stylistPicks.first?.reason == "You swapped a piece of the stylist's pick.")
        #expect(model.suggestions.first?.id == pick.id)

        model.replace(without.outfit, with: versions[1], in: model.shownSuggestions)
        #expect(model.suggestions.first?.id == versions[1].id)
        #expect(model.stylistPicks.first?.outfit.id == versions[0].id)
    }

    /// A pick's swaps go into the picks, so they are offered beside the other picks: not one that would be another
    /// pick (the list would show it twice), and not held back by a suggestion, which is another list.
    @Test func aPicksSwapsAreOfferedBesideTheOtherPicks() async throws {
        let piece = { (name: String, category: ItemCategory, hex: String, warmth: Int) in
            Item(
                id: name, name: name, category: category, colors: [ItemColor(hex: hex)], formality: 2, warmth: warmth,
                styleTags: [.minimal]
            )
        }
        let (white, grey, navy) = (
            piece("White tee", .top, "#F4F4F2", 1), piece("Grey tee", .top, "#8E8E8E", 1),
            piece("Navy tee", .top, "#22304D", 1)
        )
        let chinos = piece("Beige chinos", .bottom, "#C9B899", 2)
        let sneakers = piece("White sneakers", .shoes, "#F2F2F2", 2)
        let small = [white, grey, navy, chinos, sneakers]
        let scored = { (top: Item) in
            let outfit = Outfit(items: [top, chinos, sneakers])
            return ScoredOutfit(
                outfit: outfit, breakdown: OutfitScorer().score(outfit, context: OutfitContext(occasion: .casual)),
                coldCause: nil
            )
        }
        let (pick, other, suggestion) = (scored(white), scored(grey), scored(navy))
        // The suggestions are the navy tee's outfit; the stylist chooses the white and grey tees' outfits.
        let model = makeTodayModel(stylist: PicksByID(ids: [pick.id, other.id])) { _, _, limit, _ in
            Suggestions(outfits: limit > 5 ? [pick, other] : [suggestion])
        }
        await model.refresh(closet: small, profile: StyleProfile())
        await model.askStylist(closet: small, profile: StyleProfile())
        try #require(model.stylistPicks.map(\.outfit.id) == [pick.id, other.id])
        let anywhere = OutfitGenerator().swaps(
            replacing: white, in: pick.outfit, from: small, context: model.context(profile: StyleProfile())
        )
        try #require(Set(anywhere.map(\.id)) == Set([other.id, suggestion.id]))

        let offered = model.swaps(
            replacing: white, in: pick.outfit, closet: small, profile: StyleProfile(), listedIn: model.shownPicks
        )
        .map(\.id)

        #expect(offered == [suggestion.id])
    }
}

/// Picks the candidates with these ids, in this order.
private struct PicksByID: OutfitStylist {
    let ids: [String]

    func pick(from candidates: [ScoredOutfit], context _: OutfitContext, unit _: TemperatureUnit) async throws
        -> [StylistPick] {
        ids.compactMap { id in candidates.first { $0.id == id }.map { StylistPick(outfit: $0, reason: "Chosen.") } }
    }
}
