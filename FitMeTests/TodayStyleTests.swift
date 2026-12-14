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
}
