import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// Your style: what the screen shows, and that its edits persist and reach Today.
@MainActor
struct StyleTests {
    let container = try! Persistence.makeInMemoryContainer()
    let closet = try! DemoCloset.items()

    private var itemsByID: [String: Item] {
        Dictionary(uniqueKeysWithValues: closet.map { ($0.id, $0) })
    }

    private func outfit(_ ids: String...) -> Outfit {
        Outfit(items: ids.compactMap { itemsByID[$0] })
    }

    // MARK: What the screen shows

    /// The palette shows the colors of the user's own clothes first: a choice about a color nobody owns changes
    /// nothing yet. Clothes and shoes count, by their main color and the app's own families.
    @Test func thePaletteLeadsWithTheClosetsColors() {
        let owned = StyleSummary.closetColors(in: closet)
        let clothes = closet.filter(\.category.isCore)

        #expect(owned == Set(clothes.compactMap { $0.primaryColor?.family }))
        #expect(owned.contains(.navy))
        #expect(!owned.contains(.purple))

        let palette = StylePreferencesEditor.palette(closetColors: owned)
        #expect(palette.mine == ColorFamily.allCases.filter(owned.contains))
        #expect(palette.others == ColorFamily.allCases.filter { !owned.contains($0) })
        #expect(palette.others.contains(.purple))

        // The rest wait behind one line, unless one of them is marked: a choice is never out of sight.
        #expect(!StylePreferencesEditor.hasOpinion(on: palette.others, in: StylePreferences(lovedColors: [.navy])))
        #expect(StylePreferencesEditor.hasOpinion(on: palette.others, in: StylePreferences(avoidedColors: [.purple])))

        let noCloset = StylePreferencesEditor.palette(closetColors: [])
        #expect(noCloset.mine == ColorFamily.allCases, "before there are clothes, every color is offered alike")
        #expect(noCloset.others.isEmpty)
    }

    @Test func examplesAreTheUsersOutfitsInAPairingsColorsEachOnce() throws {
        let liked = outfit("t07", "b04", "s03")
        var profile = StyleProfile()
        profile.record(.liked, for: liked, on: TripFixtures.now)
        let pairing = try #require(profile.colorPairings(on: TripFixtures.now, minimumStrength: 0.01).liked.first)
        let other = try #require(closet.first { item in
            item.category == .top && !profile.shows(pairing, in: Outfit(items: [item] + liked.items.dropFirst()))
        })
        let lists = [liked.items.map(\.id), ["gone", "b04"], liked.items.map(\.id), [other.id, "b02", "s01"]]

        let examples = StyleSummary.outfits(showing: pairing, profile: profile, among: lists, itemsByID: itemsByID)

        #expect(examples.map(\.id) == [liked.id])
        #expect(examples.allSatisfy { profile.shows(pairing, in: $0) })
    }

    @Test func aHiddenOutfitIsListedOnlyWhileEveryPieceIsStillOwned() {
        var profile = StyleProfile()
        profile.record(.disliked, for: outfit("t07", "b04", "s03"), on: TripFixtures.now)
        profile.rejectedOutfitIDs.insert("t05+deleted+s01")

        let hidden = StyleSummary.hiddenOutfits(profile, itemsByID: itemsByID)

        #expect(hidden.map(\.id) == ["t07+b04+s03"])
        // Settings only says how many, and counts them from the closet's ids without building the pieces.
        #expect(StyleSummary.hiddenCount(profile, closetIDs: Set(itemsByID.keys)) == 1)
        #expect(StyleSummary.hiddenCount(profile, closetIDs: ["t07", "b04"]) == 0)
    }

    @Test func theSummaryLineSaysWhatIsSetAndLearned() {
        var profile = StyleProfile()
        #expect(StyleSummary.line(for: profile, hiddenCount: 0)
            == "Tell FitMe the colors you love and avoid, and see what it learned.")

        profile.preferences = StylePreferences(lovedColors: [.navy, .olive], avoidedColors: [.yellow])
        #expect(StyleSummary.line(for: profile, hiddenCount: 1) == "2 colors you love, 1 you avoid · 1 hidden outfit")

        profile.preferences = StylePreferences(avoidedColors: [.yellow], styles: [.minimal, .classic])
        #expect(StyleSummary.line(for: profile, hiddenCount: 0) == "1 color you avoid · classic, minimal")
    }

    @Test func theLearnedLineCountsPairingsInWords() {
        var profile = StyleProfile()
        profile.record(.liked, for: outfit("t07", "b04", "s03"), on: TripFixtures.now)

        #expect(StyleView.learnedLine(profile, pairings: 0)
            == "From your reactions to 3 pairings of pieces. No color pairing stands out yet.")
        #expect(StyleView.learnedLine(profile, pairings: 2).hasSuffix("2 color pairings stand out."))
    }

    // MARK: Edits

    @Test func removingAPairingAndBringingAnOutfitBackPersist() throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let look = outfit("t07", "b04", "s03")
        recorder.record(.liked, for: look, on: TripFixtures.now)
        recorder.record(.disliked, for: outfit("t05", "b02", "s01"), on: TripFixtures.now)
        let pairing = try #require(
            recorder.profile().colorPairings(on: TripFixtures.now, minimumStrength: 0.01).liked.first
        )

        recorder.forget(pairing, on: TripFixtures.now)
        recorder.bringBack(hiddenAs: outfit("t05", "b02", "s01").id)

        let stored = recorder.profile()
        #expect(!stored.colorPairings(on: TripFixtures.now, minimumStrength: 0.01).liked
            .contains { $0.id == pairing.id })
        #expect(stored.rejectedOutfitIDs.isEmpty)
        #expect(!stored.pairAffinity.isEmpty)
    }

    /// Forget everything, then un-save an outfit liked before: FitMe used to learn a dislike from that.
    @Test func unsavingAnOldLikeAfterForgettingLearnsNothing() {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let look = outfit("t07", "b04", "s03")
        recorder.like(look, occasion: .casual, on: Date.now.addingTimeInterval(-86400))

        recorder.resetLearning()
        recorder.unlike(look)

        #expect(recorder.profile().isEmpty)
        #expect(recorder.profile().affinityScore(look.items, on: .now) == 0.5)
    }

    // MARK: Today

    /// With the demo closet: avoiding the color most worn on top in today's five leaves fewer of them, still five
    /// outfits, and the same match ratings for the outfits that stay.
    @Test func avoidingAColorChangesTodaysFive() async throws {
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: StyleProfile())
        let before = model.suggestions
        let tops = before.compactMap { ($0.outfit.top ?? $0.outfit.onePiece)?.primaryColor?.family }
        let common = try #require(
            Dictionary(grouping: tops, by: \.self).max { ($0.value.count, $1.key.rawValue) < (
                $1.value.count,
                $0.key.rawValue
            ) }?.key
        )
        let wearing = { (outfits: [ScoredOutfit]) in
            outfits.count { ($0.outfit.top ?? $0.outfit.onePiece)?.primaryColor?.family == common }
        }

        let avoiding = StyleProfile(preferences: StylePreferences(avoidedColors: [common]))
        await model.refresh(closet: closet, profile: avoiding)

        #expect(model.suggestions.count == before.count)
        #expect(
            wearing(model.suggestions) < wearing(before),
            "\(common): \(wearing(before)) → \(wearing(model.suggestions))"
        )
        for kept in model.suggestions {
            if let same = before.first(where: { $0.id == kept.id }) {
                #expect(kept.rating == same.rating)
            }
        }
    }

    /// An outfit hidden on Today and brought back on Your style is suggested on Today again in the same session, and
    /// what the ✕ taught about its colors is left to fade rather than subtracted (learned taste is a faded sum). The
    /// closet is a few pieces, so every outfit fits in Today's five and nothing can crowd the hidden one out. On a
    /// full closet that leftover color nudge plus Today's variety rule can keep it just out of the top five (logged
    /// in HANDOFF, 2026-12-14).
    @Test func anOutfitBroughtBackCanBeSuggestedAgain() async throws {
        let few = ["t06", "t13", "b01", "s02", "o03"].compactMap { itemsByID[$0] }
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel()
        await model.refresh(closet: few, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)
        #expect(model.suggestions.count < 5, "every outfit the closet makes is on Today")

        model.dismiss(hidden, recorder: recorder)
        await model.refresh(closet: few, profile: recorder.profile())
        #expect(!model.suggestions.contains { $0.id == hidden.id })
        let learnedColors = recorder.profile().colorAffinity
        #expect(!learnedColors.isEmpty)

        recorder.bringBack(hiddenAs: hidden.id)
        #expect(recorder.profile().colorAffinity == learnedColors)
        model.forgetDismissals(notIn: recorder.profile().rejectedOutfitIDs)
        await model.refresh(closet: few, profile: recorder.profile())

        #expect(model.suggestions.contains { $0.id == hidden.id })
    }

    /// A hidden outfit whose shoes were since filed as a bag is listed under the id it was hidden as, and comes back
    /// under it (Codex review, 2026-12-03).
    @Test func aHiddenOutfitWithAnEditedPieceStillComesBack() throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        recorder.record(.disliked, for: outfit("t07", "b04", "s03"), on: TripFixtures.now)
        var edited = itemsByID
        edited["s03"]?.category = .bag

        let entry = try #require(StyleSummary.hiddenOutfits(recorder.profile(), itemsByID: edited).first)
        #expect(entry.id == "t07+b04+s03")
        #expect(entry.outfit.id != entry.id)

        recorder.bringBack(hiddenAs: entry.id)

        #expect(recorder.profile().rejectedOutfitIDs.isEmpty)
        #expect(recorder.profile().pairAffinity.isEmpty, "the dislike of the re-filed shoes' pairs goes too")
    }

    /// Editing a piece (its metal, whether it's in the wash) re-runs Today's suggestions, also when it's edited from
    /// an outfit's detail with Today still on screen. Wearing one, which only changes its wear history, doesn't:
    /// the list must not reshuffle under "Wear this" (Codex review, 2026-12-03).
    @Test func todayRefreshesWhenAPieceIsEditedAndNotWhenItIsWorn() {
        let model = makeTodayModel()
        let key = { (closet: [Item]) in TodayRefreshKey(model: model, closet: closet, profile: StyleProfile()) }
        let before = key(closet)

        var retagged = closet
        retagged[0].metal = .gold
        #expect(key(retagged) != before)
        var inTheWash = closet
        inTheWash[0].isAvailable = false
        #expect(key(inTheWash) != before)

        var worn = closet
        worn[0].wearCount += 1
        worn[0].lastWorn = TripFixtures.now
        #expect(key(worn) == before)
        #expect(key(closet) == before)

        // A new photo of a steel watch measures new colors, which style nothing; a beaded bracelet's are its own.
        let watch = Item(id: "w", name: "Watch", category: .watch, colors: [], formality: 3, warmth: 1, metal: .silver)
        let beads = Item(
            id: "j", name: "Beads", category: .jewelry, colors: [], formality: 2, warmth: 1, metal: .noMetal
        )
        var rephotographed = [watch, beads]
        rephotographed[0].colors = [ItemColor(hex: "#B83A32")]
        #expect(key(rephotographed) == key([watch, beads]))
        rephotographed[1].colors = [ItemColor(hex: "#B83A32")]
        #expect(key(rephotographed) != key([watch, beads]))
    }

    /// "Outfits with this watch" searches with the watch as the closet has it now, not as it was when the screen
    /// opened: sent to the laundry from an outfit's detail, it is no longer worn in every result.
    @Test func outfitsWithThisSearchWithTheItemAsItIsNow() async throws {
        let seen = AnchorLog()
        let sweater = try #require(closet.first { $0.category == .top })
        let model = makeTodayModel(anchor: sweater) { _, _, _, anchor in
            seen.record(anchor)
            return Suggestions(outfits: [])
        }
        var edited = closet
        let index = try #require(edited.firstIndex(of: sweater))
        edited[index].isAvailable = false
        edited[index].name = "Renamed"

        await model.refresh(closet: edited, profile: StyleProfile())
        #expect(seen.last?.name == "Renamed")
        #expect(seen.last?.isAvailable == false)

        // Deleted from the closet: the item as it was is all there is.
        await model.refresh(closet: closet.filter { $0 != sweater }, profile: StyleProfile())
        #expect(seen.last?.name == sweater.name)
    }

    /// An outfit's detail is open while one of its pieces is edited behind it: a swap made there afterwards starts
    /// from the pieces as they are now, and a watch since sent to the laundry isn't put back on Today.
    @Test func anOpenOutfitFollowsEditsToItsPieces() {
        let watch = Item(id: "w", name: "Watch", category: .watch, colors: [], formality: 2, warmth: 1, metal: .gold)
        let ring = Item(id: "r", name: "Ring", category: .jewelry, colors: [], formality: 2, warmth: 1)
        let open = Outfit(items: outfit("t07", "b04", "s03").items + [watch, ring])
        var now = Dictionary(uniqueKeysWithValues: (closet + [watch, ring]).map { ($0.id, $0) })
        #expect(OutfitDetailView.current(open, in: now).compositionID == open.compositionID)

        now["w"]?.isAvailable = false
        now["r"]?.metal = .silver
        now["t07"]?.name = "Renamed"
        now["b04"] = nil
        let current = OutfitDetailView.current(open, in: now)

        #expect(current.extras.map(\.id) == ["r"], "the watch is in the wash")
        #expect(current.extras.first?.metal == .silver)
        #expect(current.top?.name == "Renamed")
        #expect(current.id == open.id, "the clothes stay, also one deleted from the closet")
    }

    /// A piece filed under another category while its outfit is open: the outfit must stay the outfit it was
    /// (same clothes, same ID), or the next swap looks for a suggestion that never existed (Codex review,
    /// 2026-12-03).
    @Test func refilingAPieceDoesNotChangeWhichOutfitIsOpen() throws {
        let ring = Item(id: "r", name: "Ring", category: .jewelry, colors: [], formality: 2, warmth: 1)
        let tote = try #require(itemsByID["x02"])
        let open = Outfit(items: outfit("t07", "b04", "s03").items + [ring, tote])
        var now = Dictionary(uniqueKeysWithValues: (closet + [ring]).map { ($0.id, $0) })

        // An extra filed as clothing, or as another kind of extra, leaves the outfit; one deleted does too.
        now["r"]?.category = .midLayer
        now["x02"] = nil
        var current = OutfitDetailView.current(open, in: now)
        #expect(current.id == open.id)
        #expect(current.extras.isEmpty)
        #expect(current.midLayer == nil)
        now["r"]?.category = .hat
        #expect(OutfitDetailView.current(open, in: now).extras.isEmpty)

        // Clothing filed elsewhere keeps its place as it was; the pieces beside it still follow their edits.
        now["t07"]?.category = .midLayer
        now["b04"]?.name = "Renamed trousers"
        current = OutfitDetailView.current(open, in: now)
        #expect(current.id == open.id)
        #expect(current.top?.id == "t07")
        #expect(current.bottom?.name == "Renamed trousers")
    }

    /// Swaps in an outfit's detail are offered while the outfit is still one of Today's: after an edit took it off
    /// the list, a swap there would change nothing on Today.
    @Test func swapsAreOfferedWhileTheOutfitIsStillSuggested() async throws {
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: StyleProfile())
        let first = try #require(model.suggestions.first)
        #expect(model.isShown(first.outfit, in: model.shownSuggestions))
        #expect(
            model.isShown(Outfit(items: first.outfit.items), in: model.shownSuggestions),
            "whatever extras it wears"
        )

        var edited = closet
        let shoes = try #require(first.outfit.shoes)
        let index = try #require(edited.firstIndex(of: shoes))
        edited[index].isAvailable = false
        await model.refresh(closet: edited, profile: StyleProfile())

        #expect(!model.isShown(first.outfit, in: model.shownSuggestions))
    }

    /// Removing a learned pairing, bringing an outfit back or forgetting everything re-runs Today's suggestions. A
    /// ♥, a ✕ or the Undo of one doesn't, so the list (and the stylist's picks) stay put after a reaction (Codex
    /// review, 2026-12-03).
    @Test func todayRefreshesAfterACorrectionAndNotAfterAReaction() throws {
        let model = makeTodayModel()
        let key = { (profile: StyleProfile) in TodayRefreshKey(model: model, closet: closet, profile: profile) }
        var profile = StyleProfile()
        profile.record(.liked, for: outfit("t07", "b04", "s03"), on: TripFixtures.now)
        let learned = key(profile)

        var reacted = profile
        reacted.record(.disliked, for: outfit("t05", "b02", "s01"), on: TripFixtures.now)
        #expect(key(reacted) == learned)
        var broughtBack = reacted
        reacted.revert(.disliked, for: outfit("t05", "b02", "s01"), recordedOn: TripFixtures.now)
        #expect(key(reacted) == learned, "an Undo is not a correction")
        broughtBack.bringBack(outfit("t05", "b02", "s01"), asOf: TripFixtures.now)
        #expect(key(broughtBack) != learned)

        var corrected = profile
        try corrected.forget(
            #require(profile.colorPairings(on: TripFixtures.now, minimumStrength: 0.01).liked.first),
            asOf: TripFixtures.now
        )
        #expect(key(corrected) != learned)

        var forgotten = profile
        forgotten.forgetLearned(asOf: TripFixtures.now)
        #expect(key(forgotten) != learned)
    }
}
