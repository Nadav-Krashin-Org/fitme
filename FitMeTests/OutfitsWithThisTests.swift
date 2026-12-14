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
}
