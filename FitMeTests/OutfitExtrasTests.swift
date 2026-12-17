import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// Bags, hats, scarves and belts in the app: shown with the outfit, stored with it, and counted when it's worn.
@MainActor
struct OutfitExtrasTests {
    let container = try! Persistence.makeInMemoryContainer()

    private func demo(_ ids: String...) throws -> Outfit {
        let items = try DemoCloset.items()
        return Outfit(items: ids.compactMap { id in items.first { $0.id == id } })
    }

    private func item(_ id: String) throws -> Item {
        try #require(try DemoCloset.items().first { $0.id == id })
    }

    private static let steelWatch = Item(
        id: "w1",
        name: "Steel watch",
        category: .watch,
        colors: [ItemColor(hex: "#B4B8BE")],
        formality: 3,
        warmth: 1,
        metal: .silver
    )

    private static let tracker = Item(
        id: "w2",
        name: "Black fitness tracker",
        category: .watch,
        colors: [ItemColor(hex: "#1A1A1A")],
        formality: 1,
        warmth: 1,
        styleTags: [.sporty],
        metal: .noMetal
    )

    @Test func everyCategoryHasItsOwnName() {
        #expect(Set(ItemCategory.allCases.map(\.title)).count == ItemCategory.allCases.count)
    }

    @Test func theCardNamesTheExtrasAndTheDetailListsThemLast() throws {
        let outfit = try demo("t07", "b04", "s03", "x07", "x02")

        #expect(OutfitCard.title(for: outfit) == "Light blue oxford shirt with beige chinos")
        #expect(OutfitCard.supportingPieces(for: outfit) == "Brown suede loafers")
        #expect(OutfitCard.finishingTouches(for: outfit) == "With navy canvas tote and brown leather belt")
        #expect(
            try OutfitCard.finishingTouches(for: demo("t07", "b04", "s03", "x07", "x02", "x06"))
                == "With navy canvas tote, charcoal wool scarf, and brown leather belt"
        )
        #expect(try OutfitCard.finishingTouches(for: demo("t07", "b04", "s03")) == nil)
        #expect(outfit.wearingOrder.map(\.id) == ["t07", "b04", "s03", "x02", "x07"])
        #expect(try OutfitDetailView.role(of: item("x07")) == "Belt")
    }

    /// A dress with a jacket and a bag is three wide columns: on a narrow card they shrink together instead of
    /// spilling past the backdrop (Codex review, 2026-12-03). Two columns that fit are drawn as before.
    @Test func theCollageShrinksToFitItsWidth() {
        let wide = OutfitCollage.ColumnSizes(height: 240, mainPieces: 1, hasSide: true, extras: 1, fitting: 500)
        let narrow = OutfitCollage.ColumnSizes(height: 240, mainPieces: 1, hasSide: true, extras: 1, fitting: 300)
        let asBefore = OutfitCollage.ColumnSizes(
            height: 240,
            mainPieces: 2,
            hasSide: true,
            extras: 0,
            fitting: 300
        )

        #expect(wide.main == 252)
        #expect(narrow.main < wide.main)
        #expect(abs(narrow.main + narrow.side + narrow.extra + 2 * OutfitCollage.ColumnSizes.spacing - 300) < 0.001)
        #expect(abs(narrow.main / narrow.extra - wide.main / wide.extra) < 0.001)
        #expect(asBefore.main == 126)
        #expect(abs(asBefore.side - 240 / 3.1) < 0.001)
    }

    /// Six extras (one of each kind) share the height four used to: each is drawn smaller, never past the backdrop.
    @Test func sixExtrasStillFitTheCollagesHeight() {
        let four = OutfitCollage.ColumnSizes(height: 240, mainPieces: 2, hasSide: true, extras: 4, fitting: 500)
        let six = OutfitCollage.ColumnSizes(height: 240, mainPieces: 2, hasSide: true, extras: 6, fitting: 500)
        let one = OutfitCollage.ColumnSizes(height: 240, mainPieces: 2, hasSide: true, extras: 1, fitting: 500)

        #expect(one.extra == four.extra)
        #expect(four.extra * 4 <= 240)
        #expect(six.extra * 6 <= 240)
        #expect(six.extra < four.extra)
        #expect(six.main == four.main)
    }

    /// The caption names three extras and counts the rest, so six don't make it a paragraph.
    @Test func theCaptionNamesThreeExtrasAndCountsTheRest() throws {
        let clothes = try demo("t07", "b04", "s03")
        let two = try Outfit(items: clothes.items + [item("x02"), item("x07")])
        let five = try Outfit(items: two.allItems + [item("x05"), Self.steelWatch, Self.tracker])

        #expect(OutfitCard.finishingTouches(for: clothes) == nil)
        #expect(OutfitCard.finishingTouches(for: two) == "With navy canvas tote and brown leather belt")
        #expect(
            OutfitCard.finishingTouches(for: five)
                == "With navy canvas tote, navy baseball cap, brown leather belt, and 2 more"
        )
    }

    /// The colors measured on a watch are reflections, so it's described by its metal, to the user and to Claude.
    @Test func aWatchIsDescribedByItsMetalNotItsMeasuredColors() {
        let steel = Self.steelWatch
        let tracker = Self.tracker
        var unknown = steel
        unknown.metal = nil

        #expect(OutfitDetailView.details(of: steel) == "Silver · Smart casual")
        #expect(OutfitDetailView.details(of: unknown) == "Smart casual")
        #expect(OutfitDetailView.details(of: tracker) == "Black · Gym & lounge")
        #expect(ClaudeStylist.describe(steel).contains("silver metal"))
        #expect(!ClaudeStylist.describe(steel).contains("#"))
        #expect(ClaudeStylist.describe(unknown).contains("metal tone not known"))
        #expect(ClaudeStylist.describe(tracker).contains("#1A1A1A"))
    }

    @Test func aBagHasNoWarmthOrFitToDescribeAndAHatOnlyWarmth() throws {
        #expect(try OutfitDetailView.details(of: item("x02")) == "Navy · Casual")
        #expect(try OutfitDetailView.details(of: item("x04")) == "Grey · Casual · Warm")
        #expect(try OutfitDetailView.details(of: item("b04")).hasSuffix("fit"))
    }

    /// The silhouette is scored between the top and the trousers (`OutfitScorer.fitBalance`), so a coat's or a
    /// dress's editor doesn't promise it (Codex review, 2026-12-03).
    @Test func onlyTopsAndBottomsAreToldTheirFitIsBalanced() {
        for category in ItemCategory.allCases where category.hasFit {
            let note = ItemEditorSections.fitNote(for: category)
            #expect(note.hasPrefix("How it's cut to sit on you."))
            #expect(note.contains("balances") == (category == .top || category == .bottom), "\(category)")
        }
    }

    /// Fit is how clothing is cut. Shoes have none, and "Regular fit" on a pair of sneakers says nothing.
    @Test func shoesHaveNoFitToDescribe() throws {
        let shoes = try item("s03")
        #expect(shoes.category == .shoes)
        #expect(try !OutfitDetailView.details(of: shoes).contains("fit"))
        #expect(!ClaudeStylist.describe(shoes).contains("fit"))
    }

    @Test func wearingAnOutfitCountsAWearForItsBagAndTakingItBackUndoesThat() throws {
        let outfit = try demo("t07", "b04", "s03", "x02")
        for item in outfit.allItems {
            container.mainContext.insert(ItemRecord(item: item))
        }
        let recorder = FeedbackRecorder(context: container.mainContext)
        let tote = { try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first { $0.itemID == "x02" } }

        let entry = recorder.wear(outfit, occasion: .casual, on: TripFixtures.now)

        #expect(entry.outfitID == "t07+b04+s03")
        #expect(entry.itemIDs == ["t07", "b04", "s03", "x02"])
        #expect(try tote()?.wearCount == 1)
        #expect(try tote()?.lastWorn == TripFixtures.now)

        recorder.unwear(entry)

        #expect(try tote()?.wearCount == 0)
        #expect(try tote()?.lastWorn == nil)
    }

    /// The ♥ belongs to the clothes: with another bag it's the same saved outfit, kept as first saved.
    @Test func aSavedOutfitIsStillSavedWithAnotherBag() throws {
        let withTote = try demo("t07", "b04", "s03", "x02")
        let withMessenger = try demo("t07", "b04", "s03", "x01")
        let recorder = FeedbackRecorder(context: container.mainContext)

        recorder.like(withTote, occasion: .casual)
        recorder.saveOutfit(withMessenger, occasion: .casual)

        let saved = try container.mainContext.fetch(FetchDescriptor<SavedOutfit>())
        #expect(saved.map(\.outfitID) == [withMessenger.id])
        #expect(saved.first?.itemIDs == ["t07", "b04", "s03", "x02"])

        recorder.unlike(withMessenger)

        #expect(try container.mainContext.fetchCount(FetchDescriptor<SavedOutfit>()) == 0)
        #expect(recorder.profile().pairAffinity.isEmpty)
    }

    @Test func theStylistJudgesTheClothesAndDescribesABagWithoutAFit() throws {
        let tote = try ClaudeStylist.describe(item("x02"))
        #expect(tote.hasPrefix("Navy canvas tote (bags; "), "\(tote)")
        #expect(!tote.contains("fit"), "\(tote)")
        #expect(try ClaudeStylist.describe(item("b04")).contains("regular fit"))

        let candidates = try OutfitGenerator()
            .suggest(from: DemoCloset.items(), context: OutfitContext(occasion: .casual), limit: 2)
        let extra = try #require(candidates.first?.outfit.extras.first)

        // The stylist judges the clothes; its reason must still hold when the user changes the bag.
        #expect(!ClaudeStylist.brief(candidates: candidates, context: OutfitContext(occasion: .casual), unit: .celsius)
            .contains(extra.name))
    }

    /// The bag was taken off a suggestion before the stylist was asked: its pick of the same clothes comes without
    /// the bag too, so editing the pick can't bring the bag back (Codex review, 2026-12-03).
    @Test func aStylistPickWearsTheExtrasItsSuggestionHasNow() async throws {
        let closet = try DemoCloset.items()
        let model = makeTodayModel(stylist: FakeStylist(picksBest: true))
        await model.refresh(closet: closet, profile: StyleProfile())
        let suggestion = try #require(model.suggestions.first)
        let bag = try #require(suggestion.outfit.extras.first { $0.category == .bag })
        let without = try #require(
            model.swaps(replacing: bag, in: suggestion.outfit, closet: closet, profile: StyleProfile()).last
        )
        model.replace(suggestion.outfit, with: without, in: model.shownSuggestions)

        await model.askStylist(closet: closet, profile: StyleProfile())

        let pick = try #require(model.stylistPicks.first)
        #expect(pick.outfit.id == suggestion.id)
        #expect(pick.outfit.outfit == without.outfit)
    }

    /// A ♥ after the suggestions were made changes what the same clothes would score now. Taking the bag off must
    /// not move the card's match, and a stylist pick of the same clothes loses the bag too (Codex review, 2026-12-03).
    @Test func editingExtrasKeepsTheCardsScoreAndEditsTheStylistsPickToo() async throws {
        let closet = try DemoCloset.items()
        let model = makeTodayModel(stylist: FakeStylist(picksBest: true))
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        let suggestion = try #require(model.suggestions.first)
        try #require(model.stylistPicks.first?.outfit.id == suggestion.id)
        let bag = try #require(suggestion.outfit.extras.first { $0.category == .bag })
        var sinceLiked = StyleProfile()
        sinceLiked.record(.liked, for: suggestion.outfit, on: .now)

        let without = try #require(
            model.swaps(replacing: bag, in: suggestion.outfit, closet: closet, profile: sinceLiked).last
        )
        model.replace(suggestion.outfit, with: without, in: model.shownSuggestions)

        #expect(without.score != suggestion.score, "the same clothes score higher once liked")
        #expect(model.suggestions.first?.score == suggestion.score)
        #expect(model.suggestions.first?.outfit == without.outfit)
        #expect(model.stylistPicks.first?.outfit.outfit == without.outfit)
        #expect(model.stylistPicks.first?.outfit.score == suggestion.score)
    }

    @Test func aTripDayWhoseClothesWereDeletedIsNotAnOutfit() throws {
        var details = TripFixtures.trip()
        let bag = try item("x02")
        let planned = PlannedOutfit(dayIndex: 0, occasion: .travel, itemIDs: ["deleted top", "deleted jeans", bag.id])
        details.outfits = [planned]

        #expect(TripPlanner.scored(planned, in: details, itemsByID: [bag.id: bag]) == nil)
    }

    @Test func aBagCanBeSwappedOrLeftOffFromToday() async throws {
        let closet = try DemoCloset.items()
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: StyleProfile())
        let suggestion = try #require(model.suggestions.first { $0.outfit.extras.contains { $0.category == .bag } })
        let bag = try #require(suggestion.outfit.extras.first { $0.category == .bag })

        let options = model.swaps(replacing: bag, in: suggestion.outfit, closet: closet, profile: StyleProfile())
        let without = try #require(options.last)
        model.replace(suggestion.outfit, with: without, in: model.shownSuggestions)

        #expect(options.allSatisfy { $0.id == suggestion.id })
        #expect(!without.outfit.extras.contains { $0.category == .bag })
        #expect(model.suggestions.first { $0.id == suggestion.id }?.outfit == without.outfit)
        #expect(model.suggestions.map(\.id).contains(suggestion.id))

        let back = model.additions(of: .bag, to: without.outfit, closet: closet, profile: StyleProfile())
        #expect(back.first?.outfit == suggestion.outfit, "the bag it came with is offered first")
    }

    /// Today's swaps offer every version that passes, not the best 8 (Nadav, 2026-12-17): twelve copies of the
    /// worn top and bag, under other ids, are each one version more.
    @Test func todaysSwapsOfferEveryOption() async throws {
        let demo = try DemoCloset.items()
        let model = makeTodayModel()
        await model.refresh(closet: demo, profile: StyleProfile())
        let suggestion = try #require(model.suggestions.first { $0.outfit.extras.contains { $0.category == .bag } })
        let top = try #require(suggestion.outfit.top)
        let bag = try #require(suggestion.outfit.extras.first { $0.category == .bag })
        let copies = (0 ..< 12).flatMap { index in
            [top, bag].map { piece in
                var copy = piece
                copy.id = "\(piece.id) copy \(index)"
                return copy
            }
        }
        let closet = demo + copies

        let tops = model.swaps(replacing: top, in: suggestion.outfit, closet: closet, profile: StyleProfile())
        let bags = model.swaps(replacing: bag, in: suggestion.outfit, closet: closet, profile: StyleProfile())
        let without = Outfit(items: suggestion.outfit.allItems.filter { $0 != bag })
        let added = model.additions(of: .bag, to: without, closet: closet, profile: StyleProfile())

        #expect(tops.count(where: { $0.outfit.top?.id.hasPrefix("\(top.id) copy") == true }) == 12)
        #expect(bags.count(where: { $0.outfit.extras.contains { $0.id.hasPrefix("\(bag.id) copy") } }) == 12)
        #expect(added.count(where: { $0.outfit.extras.contains { $0.id.hasPrefix("\(bag.id) copy") } }) == 12)
        #expect(added.contains { $0.outfit == suggestion.outfit })
    }
}
