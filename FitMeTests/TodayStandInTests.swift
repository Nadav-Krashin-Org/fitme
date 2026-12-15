import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// Today on an occasion the closet can't dress: the note of what it lacks, and under it the closest outfits it
/// makes, never called that occasion's and never graded. Nadav, 2026-12-15: "Keep Formal strict" and "Show the
/// outfits it can make and show a note".
@MainActor
struct TodayStandInTests {
    let container = try! Persistence.makeInMemoryContainer()
    let everyday = TodayOccasionGapTests.everyday
    /// Pieces a swap can choose that no outfit on screen wears. In the everyday closet every other version of an
    /// outfit is already in the list, and a swap never repeats one.
    let spare = [
        Item(
            id: "Light blue oxford shirt", name: "Light blue oxford shirt", category: .top,
            colors: [ItemColor(hex: "#A9C4E4")], formality: 4, warmth: 1, fabric: .cotton
        ),
        Item(
            id: "Navy chinos", name: "Navy chinos", category: .bottom, colors: [ItemColor(hex: "#22304D")],
            formality: 3, warmth: 2, fabric: .cotton
        ),
    ]
    let lacksFormal = "Nothing in your closet is dressy enough for Formal yet: it takes dress trousers, dress shoes, "
        + "and a blazer or suit jacket."

    private func formal(_ closet: [Item], anchor: Item? = nil, feelsLikeC: Double = 15) async -> TodayModel {
        let model = makeTodayModel(anchor: anchor)
        model.occasion = .formal
        model.feelsLikeC = feelsLikeC
        await model.refresh(closet: closet, profile: StyleProfile())
        return model
    }

    @Test func aFormalDayShowsTheClosestOutfitsUnderWhatTheClosetLacks() async throws {
        let model = await formal(everyday)

        try #require(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.standIn == .date })
        #expect(model.showsStandIns)
        #expect(model.standInNote == lacksFormal)
        #expect(model.coldNote(profile: StyleProfile()) == nil)
    }

    /// The note is about the outfits it is shown with: none over a closet's own outfits.
    @Test func aClosetThatDressesTheOccasionHasNoNote() async throws {
        let closet = everyday + TodayGapWhileSearchingTests().formalRest + [TodayGapWhileSearchingTests().oxfords]
        let model = await formal(closet)

        try #require(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.standIn == nil })
        #expect(!model.showsStandIns)
        #expect(model.standInNote == nil)
    }

    /// A stand-in scored great as the occasion it was found as still shows no grade: not on its card, and not on
    /// the swaps its detail offers.
    @Test func aStandInShowsNoGradeWhateverItScored() async throws {
        let model = await formal(everyday)
        let shown = try #require(model.suggestions.first)
        let great = try #require(
            try OutfitGenerator().strictSuggestions(from: DemoCloset.items(), context: OutfitContext(occasion: .casual))
                .first { $0.rating == .great }
        )
        let greatStandIn = ScoredOutfit(
            outfit: shown.outfit, breakdown: great.breakdown, coldCause: nil, standIn: shown.standIn
        )
        try #require(greatStandIn.rating == .great)
        #expect(greatStandIn.matchTitle == "Closest you have")
        #expect(great.matchTitle == "Great match")

        let shoes = try #require(shown.outfit.shoes)
        let top = try #require(shown.outfit.top)
        let options = model.swaps(replacing: shoes, in: shown.outfit, closet: everyday + spare, profile: StyleProfile())
            + model.swaps(replacing: top, in: shown.outfit, closet: everyday + spare, profile: StyleProfile())
        try #require(!options.isEmpty)
        #expect(options.allSatisfy { $0.standIn == .date && $0.matchTitle == "Closest you have" })
    }

    /// The detail says what the outfit isn't, and never that it's dressed right for anything. Its weather and
    /// colors are said as for any outfit, judged as the occasion it was found as.
    @Test func theDetailSaysWhatTheOutfitIsNot() async throws {
        let model = await formal(everyday)
        let shown = try #require(model.suggestions.first)
        let scoredFor = try #require(model.scoredFor(shown))
        #expect(scoredFor.occasion == .date)
        let shortfall = try #require(model.shortfall(of: shown))
        #expect(shortfall == "Not Formal: it takes dress trousers, dress shoes, and a blazer or suit jacket.")

        let said = try #require(OutfitExplanation.text(
            for: shown.outfit, context: scoredFor, unit: .celsius, shortfall: shortfall
        ))
        #expect(said.hasPrefix(shortfall + " "))
        #expect(!said.contains("Dressed right"))
    }

    @Test func theShortfallInEachCase() {
        let says = { (gap: OccasionGap, occasion: Occasion) in
            TodayModel.shortfall(gap, occasion: occasion, wardrobe: .menswear)
        }
        #expect(says(.missing([.shoes]), .formal) == "Not Formal: it takes dress shoes.")
        #expect(says(.missing([.bottom], inLaundry: [.shoes]), .formal)
            == "Not Formal: it takes dress trousers, and your dress shoes are in the laundry.")
        #expect(says(.missing([], inLaundry: [.shoes]), .formal) == "Not Formal: your dress shoes are in the laundry.")
        #expect(says(.nothingGoesTogether, .formal)
            == "Not Formal: your dressy pieces don't make a Formal outfit together yet.")
        #expect(says(.missing([.top, .bottom, .shoes]), .sport)
            == "Not made for a workout: it takes workout tops, bottoms, and shoes.")
        #expect(says(.missing([.top]), .work) == "Not right for Work: it takes tops for work.")
    }

    /// Too cold as every occasion down the table: the note says so of these outfits only. The closet isn't said
    /// to have nothing warm enough: its hoodie would be, on a casual day.
    @Test func aColdStandInSaysOnlyTheseAreTooCold() async throws {
        let closet = everyday.filter { $0.category != .outerwear }
        let model = await formal(closet, feelsLikeC: -5)

        try #require(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.standIn == .date && !$0.isWarmEnough })
        #expect(model
            .coldNote(profile: StyleProfile()) == "None of these is warm enough for -5°. These are the warmest.")
        #expect(model.standInNote == lacksFormal)
    }

    /// A dry 32° Formal day with sneakers as the only shoes: the first card is the shirt with chinos, the closest
    /// to Formal, not a tee that was the best date. Nadav, 2026-12-15: "shirt with trousers leads, the usual score
    /// breaks ties".
    @Test func onAHotFormalDayTheShirtWithChinosLeads() async throws {
        let piece = { (name: String, category: ItemCategory, hex: String, formality: Int, warmth: Int) in
            Item(
                id: name,
                name: name,
                category: category,
                colors: [ItemColor(hex: hex)],
                formality: formality,
                warmth: warmth
            )
        }
        let shirt = piece("White oxford shirt", .top, "#F4F4F2", 4, 1)
        let chinos = piece("Stone chinos", .bottom, "#D8C8A8", 3, 2)
        let closet = [
            piece("White sneakers", .shoes, "#F4F4F2", 2, 2), shirt, piece("Cream knit polo", .top, "#EDE6D6", 3, 2),
            piece("White tee", .top, "#FFFFFF", 2, 1), piece("Navy tee", .top, "#22304D", 2, 1),
            piece("Charcoal trousers", .bottom, "#36383C", 3, 3), chinos,
            piece("Olive cargo shorts", .bottom, "#6B6A4A", 2, 1),
        ]
        let model = await formal(closet, feelsLikeC: 32)

        let first = try #require(model.suggestions.first)
        #expect(first.standIn == .date)
        #expect(first.outfit.top == shirt && first.outfit.innerTop == nil && first.outfit.bottom == chinos)
    }

    /// Worn or saved, a stand-in has no occasion: it wasn't worn as Formal, and Date wasn't chosen.
    @Test func aStandInIsWornAndSavedWithNoOccasion() async throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = await formal(everyday)
        let shown = try #require(model.suggestions.first)

        model.toggleWorn(shown, recorder: recorder)
        model.toggleSaved(shown, isSaved: false, recorder: recorder)

        let worn = try container.mainContext.fetch(FetchDescriptor<WearEntry>())
        try #require(worn.count == 1)
        #expect(worn[0].occasion == nil)
        let saved = try container.mainContext.fetch(FetchDescriptor<SavedOutfit>())
        try #require(saved.count == 1)
        #expect(saved[0].occasion == nil)
    }

    /// The stylist chooses among outfits for the occasion; stand-ins are none.
    @Test func theStylistIsNotAskedToChooseAmongStandIns() async throws {
        let model = await formal(everyday)
        try #require(model.showsStandIns)

        await model.askStylist(closet: everyday, profile: StyleProfile())

        #expect(model.stylistPicks.isEmpty)
        #expect(model.stylist == .failed("Nothing in your closet fits this occasion and weather."))
    }

    /// A swap in a stand-in's detail is found as the occasion it was, and takes its place still a stand-in.
    @Test func aSwappedStandInIsStillOne() async throws {
        let model = await formal(everyday)
        let shown = try #require(model.suggestions.first)
        let top = try #require(shown.outfit.top)
        let swapped = try #require(
            model.swaps(replacing: top, in: shown.outfit, closet: everyday + spare, profile: StyleProfile()).first
        )

        model.replace(shown.outfit, with: swapped, in: model.shownSuggestions)

        let placed = try #require(model.suggestions.first { $0.id == swapped.id })
        #expect(placed.standIn == .date)
    }

    /// A stand-in hidden on Formal, then the occasion changes: Undo takes the hide back but doesn't put a Formal
    /// stand-in among the casual outfits.
    @Test func undoAfterAChangeOfOccasionDoesNotPutTheOutfitBack() async throws {
        let recorder = FeedbackRecorder(context: container.mainContext)
        let model = makeTodayModel()
        model.occasion = .formal
        await model.refresh(closet: everyday, profile: recorder.profile())
        let hidden = try #require(model.suggestions.first)
        try #require(hidden.standIn != nil)
        model.dismiss(hidden, recorder: recorder)
        let undo = try #require(model.toast?.undo)

        model.occasion = .casual
        await model.refresh(closet: everyday, profile: recorder.profile())
        let casual = model.suggestions
        undo()

        #expect(model.suggestions == casual)
        #expect(!model.suggestions.contains { $0.standIn != nil })
        #expect(!recorder.profile().rejects(hidden.outfit))
    }

    /// "Outfits with this" on an occasion the closet can't dress: the closest outfits with the piece, under the note.
    @Test func outfitsWithAPieceOnAGapDayAreStandInsWithIt() async throws {
        let shirt = try #require(everyday.first { $0.name == "White oxford shirt" })
        let model = await formal(everyday, anchor: shirt)

        try #require(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.standIn != nil && $0.outfit.contains(shirt) })
        #expect(model.standInNote == lacksFormal)
    }

    /// Around a piece on an occasion the closet can dress, nothing changes: its own outfits, no note.
    @Test func outfitsWithAPieceOnAnOccasionTheClosetDressesAreUnchanged() async throws {
        let closet = everyday + TodayGapWhileSearchingTests().formalRest + [TodayGapWhileSearchingTests().oxfords]
        let shirt = try #require(closet.first { $0.name == "White oxford shirt" })
        let model = await formal(closet, anchor: shirt)

        try #require(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.standIn == nil && $0.outfit.contains(shirt) })
        #expect(model.standInNote == nil)
    }

    /// A detail opened on a Date outfit, then the occasion changes to Formal, whose closest outfits are the same
    /// clothes found as a Date stand-in: the detail no longer offers swaps, and a swap made from it changes nothing
    /// on the new list. It was opened on the Date list, and its badge and explanation are still Date's.
    @Test func aDetailOpenedBeforeANewSearchChangesNothingAfterIt() async throws {
        let model = makeTodayModel()
        model.occasion = .date
        model.feelsLikeC = 15
        await model.refresh(closet: everyday, profile: StyleProfile())
        let opened = try #require(model.suggestions.first)
        try #require(opened.standIn == nil)
        let search = model.shownSuggestions
        let top = try #require(opened.outfit.top)
        let swapped = try #require(
            model.swaps(replacing: top, in: opened.outfit, closet: everyday + spare, profile: StyleProfile()).first
        )
        try #require(model.isShown(opened.outfit, in: search))

        model.occasion = .formal
        await model.refresh(closet: everyday, profile: StyleProfile())
        try #require(model.suggestions.contains { $0.id == opened.id && $0.standIn == .date })
        let formal = model.suggestions

        #expect(!model.isShown(opened.outfit, in: search))
        model.replace(opened.outfit, with: swapped, in: search)
        #expect(model.suggestions == formal)
        #expect(model.isShown(opened.outfit, in: model.shownSuggestions))
    }

    /// While a search for another temperature runs, the stand-ins on screen keep the cold note of the day they were
    /// found for.
    @Test func aColdNoteWhileANewSearchRunsIsForTheOutfitsShown() async throws {
        let gate = GatedSearch()
        let closet = everyday.filter { $0.category != .outerwear }
        let model = makeTodayModel(search: gate.search)
        model.occasion = .formal
        model.feelsLikeC = -5
        await model.refresh(closet: closet, profile: StyleProfile())
        let said = "None of these is warm enough for -5°. These are the warmest."
        try #require(model.coldNote(profile: StyleProfile()) == said)
        gate.hold()

        model.feelsLikeC = 2
        let search = Task { await model.refresh(closet: closet, profile: StyleProfile()) }
        await waitUntil { gate.arrived == 1 }
        #expect(model.coldNote(profile: StyleProfile()) == said)

        gate.release(0)
        await search.value
    }

    /// The note says the gap the search found with the outfits, not one worked out again from the closet.
    @Test func theNoteIsTheGapFoundWithTheOutfits() async throws {
        let model = makeTodayModel(search: { closet, context, limit, anchor in
            let found = OutfitGenerator().suggest(from: closet, context: context, limit: limit, mustInclude: anchor)
            return Suggestions(outfits: found, gap: .missing([], inLaundry: [.shoes]))
        })
        model.occasion = .formal
        await model.refresh(closet: everyday, profile: StyleProfile())

        try #require(model.showsStandIns)
        #expect(model.standInNote == "Your dress shoes are in the laundry.")
    }

    /// "Outfits with this" on a gap day: a stand-in's swaps keep the piece, and stay stand-ins.
    @Test func swapsAroundAPieceOnAGapDayKeepThePiece() async throws {
        let shirt = try #require(everyday.first { $0.name == "White oxford shirt" })
        let model = await formal(everyday, anchor: shirt)
        let shown = try #require(model.suggestions.first)
        let standIn = try #require(shown.standIn)
        let bottom = try #require(shown.outfit.bottom)

        let versions = model.swaps(
            replacing: bottom,
            in: shown.outfit,
            closet: everyday + spare,
            profile: StyleProfile()
        )

        try #require(!versions.isEmpty)
        #expect(versions.allSatisfy { $0.outfit.contains(shirt) && $0.standIn == standIn })
        #expect(model.swaps(replacing: shirt, in: shown.outfit, closet: everyday + spare, profile: StyleProfile())
            .isEmpty)
    }
}
