import FitEngine
import Foundation
import Testing
@testable import FitMe

/// "Outfits with this" on cold days: what the suggestions and the note above them say about warmth.
@MainActor
struct OutfitsWithThisTests {
    let closet = try! DemoCloset.items()

    /// Nadav's morning: 8° now and 19° later, dressed 3° warmer because he runs warm, "Outfits with this" for a fleece.
    /// It read "Nothing in your closet is warm enough" with coats in the closet. With only tees to go under it, the
    /// fleece gets a jacket over it, and the outfit's shoes can still be swapped.
    @Test func outfitsWithAMidLayerAreWarmEnoughOnAColdMorning() async throws {
        let fleece = try #require(closet.first { $0.id == "m05" })
        let closet = closet.filter { $0.category != .top || $0.warmth == 1 }
        let forecast = DayForecast(feelsLikeNowC: 8, feelsLikeMinC: 5, feelsLikeMaxC: 19, precipitationChance: 0)
        let model = makeTodayModel(weather: FakeWeather(result: .success(forecast)), anchor: fleece)
        let runsWarm = StyleProfile(temperatureFeel: .runsWarm)
        await model.loadWeather()

        await model.refresh(closet: closet, profile: runsWarm)

        let first = try #require(model.suggestions.first)
        #expect(model.suggestions.allSatisfy { $0.isWarmEnough && $0.outfit.contains(fleece) })
        #expect(first.outfit.outerwear != nil)
        #expect(model.coldNote(profile: runsWarm) == nil)
        let shoes = try #require(first.outfit.shoes)
        #expect(!model.swaps(replacing: shoes, in: first.outfit, closet: closet, profile: runsWarm).isEmpty)
    }

    /// On "Outfits with this", outfits too cold only because of the piece don't say the closet lacks a coat.
    @Test func whenOnlyThePieceIsTooColdTheNoteSaysSo() async throws {
        let outfit = Outfit(items: Array(closet.prefix(1)))
        let breakdown = OutfitScorer().score(outfit, context: makeTodayModel().context())
        let tooCold = ScoredOutfit(outfit: outfit, breakdown: breakdown, coldCause: .pieceAskedFor)
        #expect(TodayModel.coldNote(for: [tooCold], coolestC: 2.2, unit: .celsius)
            == "No outfit with this piece is warm enough for 2°. These are the warmest it makes.")

        // At 0° an outfit needs warmth 7. Around the denim jacket the most this closet makes is 6 (tee, fleece,
        // jacket); with the parka over the fleece it makes 9.
        func piece(_ id: String, _ category: ItemCategory, warmth: Int) -> Item {
            Item(id: id, name: id, category: category, colors: [], formality: 2, warmth: warmth)
        }
        let denimJacket = piece("denim jacket", .outerwear, warmth: 2)
        let closet = [
            denimJacket, piece("parka", .outerwear, warmth: 5), piece("fleece", .midLayer, warmth: 3),
            piece("tee", .top, warmth: 1), piece("jeans", .bottom, warmth: 3), piece("boots", .shoes, warmth: 4),
            piece("tote", .bag, warmth: 1),
        ]
        let freezing = makeTodayModel()
        freezing.feelsLikeC = 0
        await freezing.refresh(closet: closet, profile: StyleProfile())
        #expect(freezing.suggestions.first?.isWarmEnough == true)

        let model = makeTodayModel(anchor: denimJacket)
        model.feelsLikeC = 0
        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(model.suggestions.first?.coldCause == .pieceAskedFor)
        #expect(model.coldNote(profile: StyleProfile())?.hasPrefix("No outfit with this piece") == true)

        // Another bag doesn't change why: the versions offered say the same.
        let shown = try #require(model.suggestions.first)
        let bare = Outfit(items: shown.outfit.items)
        let withBag = model.additions(of: .bag, to: bare, closet: closet, profile: StyleProfile())
        #expect(withBag.first?.coldCause == .pieceAskedFor)
    }

    /// The piece the outfits are built around was asked for, so its detail offers no swap for it: not another one,
    /// and not going without it. Every other piece can still be swapped, and on Today every piece can. Asked of the
    /// swaps Today gives the detail, as its rows ask.
    @Test func theAskedPieceOffersNoSwapControls() async throws {
        let fleece = try #require(closet.first { $0.id == "m05" })
        let around = makeTodayModel(anchor: fleece)
        await around.refresh(closet: closet, profile: StyleProfile())
        let withIt = try #require(around.suggestions.first)
        let shoes = try #require(withIt.outfit.shoes)
        #expect(!swapping(for: around).offersSwap(of: fleece, in: withIt.outfit))
        #expect(swapping(for: around).offersSwap(of: shoes, in: withIt.outfit))

        let today = makeTodayModel()
        await today.refresh(closet: closet, profile: StyleProfile())
        let first = try #require(today.suggestions.first)
        #expect(first.outfit.allItems.allSatisfy { swapping(for: today).offersSwap(of: $0, in: first.outfit) })
    }

    /// The belt asked for goes to the laundry from the open detail, which then shows the outfit without it while
    /// the suggestions are searched again. Nothing it offers or applies leaves the card without the belt.
    @Test func anOutfitThatLostTheAskedPieceTakesNoEdits() async throws {
        let belt = try #require(closet.first { $0.category == .belt })
        let model = makeTodayModel(anchor: belt)
        await model.refresh(closet: closet, profile: StyleProfile())
        let shown = try #require(model.suggestions.first)
        try #require(shown.outfit.contains(belt))
        let withoutIt = Outfit(items: shown.outfit.allItems.filter { $0 != belt })
        let laundered = closet.map { piece in
            var piece = piece
            piece.isAvailable = piece != belt && piece.isAvailable
            return piece
        }
        let kinds: [ItemCategory] = [.belt, .bag, .watch, .hat, .scarf, .jewelry]
        let elsewhere = makeTodayModel()
        try #require(kinds.contains {
            !elsewhere.additions(of: $0, to: withoutIt, closet: laundered, profile: StyleProfile()).isEmpty
        })

        for kind in kinds {
            #expect(model.additions(of: kind, to: withoutIt, closet: laundered, profile: StyleProfile()).isEmpty)
        }
        let lost = ScoredOutfit(outfit: withoutIt, breakdown: shown.breakdown, coldCause: nil)
        model.replace(shown.outfit, with: lost, in: model.shownSuggestions)
        #expect(model.suggestions.first?.outfit.contains(belt) == true)
    }

    private func swapping(for model: TodayModel) -> OutfitDetailView.Swapping {
        OutfitPlanner.swapping(
            model: model,
            scoredFor: model.suggestedFor,
            list: model.shownSuggestions,
            closet: { closet },
            profile: { StyleProfile() }
        )
    }
}
