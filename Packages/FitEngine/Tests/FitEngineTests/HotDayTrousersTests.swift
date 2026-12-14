import Foundation
import Testing
@testable import FitEngine

/// Long trousers in real heat. Nadav, who runs warm, was shown long drawstring pants as a great match at 31°, which
/// he dresses as 34°. They are never forbidden (some days and some closets have nothing else), but they aren't a
/// great match there, and shorts come first.
struct HotDayTrousersTests {
    private static let tee = piece("tee", .top, "#F2F0EA", warmth: 1)
    private static let pants = piece("pants", .bottom, "#2B2B2B", warmth: 2, fit: .relaxed)
    private static let shorts = piece("shorts", .bottom, "#1F2A44", warmth: 1)
    private static let jeans = piece("jeans", .bottom, "#2B3A55", warmth: 3)
    private static let skirt = piece("midi skirt", .bottom, "#2B2B2B", warmth: 2)
    private static let sneakers = piece("sneakers", .shoes, "#F2F0EA", warmth: 2)

    private static func piece(
        _ id: String,
        _ category: ItemCategory,
        _ hex: String,
        warmth: Int,
        fit: Fit = .regular
    ) -> Item {
        Item(
            id: id,
            name: id,
            category: category,
            colors: [ItemColor(hex: hex, proportion: 1)],
            formality: 2,
            warmth: warmth,
            fit: fit,
            styleTags: [.minimal],
            fabric: category == .shoes ? nil : .cotton
        )
    }

    private func day(
        _ feelsLike: Double,
        feel: TemperatureFeel = .average,
        _ occasion: Occasion = .casual
    ) -> OutfitContext {
        OutfitContext(
            occasion: occasion,
            weather: Weather(feelsLikeC: feelsLike),
            date: Fixtures.startDate,
            profile: StyleProfile(temperatureFeel: feel)
        )
    }

    private func scored(_ bottom: Item, _ context: OutfitContext) -> ScoredOutfit {
        let outfit = Outfit(items: [Self.tee, bottom, Self.sneakers])
        return ScoredOutfit(outfit: outfit, breakdown: OutfitScorer().score(outfit, context: context))
    }

    @Test func longTrousersAreNotAGreatMatchAtThirtyFourDegrees() {
        let hot = day(31, feel: .runsWarm)
        #expect(hot.dressingWeather.feelsLikeC == 34)
        let long = scored(Self.pants, hot)

        #expect(long.rating < .great, "\(long.score)")
        #expect(scored(Self.shorts, hot).score > long.score)
        // What the weather score leaves of a blend that is perfect in every other way is below great. Only the
        // user's own liking, added on top of the blend, can lift it there.
        let weights = ScoreWeights()
        let sum = weights.color + weights.pattern + weights.formality + weights.occasion + weights.weather
            + weights.shoes + weights.style + weights.fit + weights.statement + weights.novelty
        #expect(100 - (1 - long.breakdown.weather) * weights.weather / sum * 100 < MatchRating.greatFrom)
    }

    @Test func shortsAreSuggestedBeforeLongTrousersInTheHeat() {
        let closet = [Self.tee, Self.pants, Self.shorts, Self.sneakers]
        let found = OutfitGenerator().suggest(from: closet, context: day(31, feel: .runsWarm))
        #expect(found.first?.outfit.bottom == Self.shorts)
        #expect(found.map(\.outfit.bottom).contains(Self.pants))
    }

    /// A normal summer day: long trousers score as they do at 24°.
    @Test(arguments: [26.0, 28, 29])
    func longTrousersStayFineOnWarmDays(feelsLike: Double) {
        let long = scored(Self.pants, day(feelsLike))
        #expect(long.breakdown.weather == 1)
        #expect(long.score == scored(Self.pants, day(24)).score)
        #expect(long.rating == .great)
    }

    /// The heat costs long trousers more the hotter it gets, never the other way round.
    @Test func longTrousersLoseGroundStepByStepAboveTwentyNine() {
        let weather = [29.0, 31, 33, 34, 38].map { scored(Self.pants, day($0)).breakdown.weather }
        #expect(weather == weather.sorted(by: >))
        #expect(Set(weather).count == 4)
    }

    /// Shorts lose nothing to the heat, and long trousers are never forbidden by it.
    @Test(arguments: [24.0, 27, 28, 30, 32, 34, 38])
    func shortsAreAtLeastAsGoodAndLongTrousersAreAllowed(feelsLike: Double) {
        let context = day(feelsLike)
        #expect(scored(Self.shorts, context).breakdown.weather >= scored(Self.pants, context).breakdown.weather)
        #expect(Rules.isEligible(Self.pants, for: context))
    }

    /// At the office, a dinner or a date long trousers are the right choice in any heat: they score as they did,
    /// comfortable to 34°.
    @Test(arguments: [Occasion.work, .formal, .smartCasual, .date], [30.0, 32, 34])
    func whereShortsAreNotWornLongTrousersKeepTheirScore(occasion: Occasion, feelsLike: Double) {
        #expect(OutfitScorer.longTrousersHeatFit(Self.pants, feelsLike: feelsLike, occasion: occasion) == nil)
        #expect(OutfitScorer.pieceFit(Self.pants, feelsLike: feelsLike, layered: false) == 1)
    }

    /// An office day at 34° from the fixture closet: long trousers are among the suggestions, and no suggestion
    /// loses anything to the weather.
    @Test func anOfficeDayInTheHeatIsDressedAsBefore() throws {
        let office = Fixtures.context(.work, Weather(feelsLikeC: 34))
        let found = OutfitGenerator().suggest(from: Fixtures.closet, context: office)
        let inTrousers = try #require(found.first { $0.outfit.bottom.map { !$0.isSkirt } == true })
        #expect(inTrousers.outfit.bottom?.warmth == 2, "\(inTrousers.id)")
        for suggestion in found {
            #expect(suggestion.breakdown.weather == 1, "\(suggestion.id)")
        }
    }

    /// A skirt leaves the legs bare: it isn't long trousers, whatever its weight.
    @Test func aSkirtIsNotLongTrousers() {
        #expect(scored(Self.skirt, day(34)).breakdown.weather == 1)
        #expect(scored(Self.skirt, day(34)).score == scored(Self.skirt, day(26)).score)
    }

    /// Jeans and heavier trousers keep the bands they had up to 33°: comfortable to 27°, 0.7 of the weather score up
    /// to 4° past it and 0.4 beyond. Above 33° they were 0.4 too, more than the 0.2 chinos get there; heavier
    /// trousers are never the better choice in the heat, so they get no more than light ones.
    @Test(arguments: [(27.0, 1.0), (30, 0.7), (31, 0.7), (32, 0.4), (33, 0.4), (36, 0.2)])
    func heavierTrousersScoreAsBeforeUpToThirtyThree(feelsLike: Double, weather: Double) {
        #expect(scored(Self.jeans, day(feelsLike)).breakdown.weather == weather)
    }

    /// At the office jeans keep their band in any heat, as chinos do.
    @Test func heavierTrousersKeepTheirScoreWhereShortsAreNotWorn() {
        #expect(scored(Self.jeans, day(36, .date)).breakdown.weather == 0.4)
    }

    /// Lighter trousers never score worse in the heat than heavier ones.
    @Test(arguments: Array(26 ... 40))
    func theLighterTrousersNeverScoreWorseInTheHeat(feelsLike: Int) {
        let hot = day(Double(feelsLike))
        let woolTrousers = Item(
            id: "wool trousers",
            name: "wool trousers",
            category: .bottom,
            colors: [ItemColor(hex: "#5A5A5A", proportion: 1)],
            formality: 2,
            warmth: 3,
            styleTags: [.minimal],
            fabric: .wool
        )
        let chinos = scored(Self.pants, hot).breakdown.weather
        let jeans = scored(Self.jeans, hot).breakdown.weather
        #expect(chinos >= jeans)
        #expect(jeans >= scored(woolTrousers, hot).breakdown.weather)
    }

    /// A run warms you up by 6°: at 27° joggers are worn as at 33°, and shorts are the better kit.
    @Test func joggersOnAWarmRunLoseToShorts() {
        let run = day(27, .sport)
        #expect(scored(Self.pants, run).breakdown.weather == 0.4)
        #expect(scored(Self.shorts, run).breakdown.weather == 1)
    }

    @Test(arguments: [34.0, 38])
    func longTrousersAreStillWornWhenThereAreNoShorts(feelsLike: Double) throws {
        let closet = [Self.tee, Self.pants, Self.sneakers]
        let only = try #require(OutfitGenerator().suggest(from: closet, context: day(feelsLike)).first)
        #expect(only.outfit.bottom == Self.pants)
        #expect(only.isWarmEnough)
        #expect(Rules.isValid(only.outfit, context: day(feelsLike)))
    }

    @Test func aHotTripPacksShortsWhenTheClosetHasThem() throws {
        let trip = Fixtures.days(4, weather: Weather(feelsLikeC: 34), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: Fixtures.closet, trip: trip)

        #expect(result.uncovered.isEmpty, "\(result.summary)")
        #expect(result.items.contains { $0.category == .bottom && $0.warmth == 1 })
        for assignment in result.assignments {
            let outfit = try #require(assignment.outfit?.outfit)
            if let bottom = outfit.bottom {
                #expect(bottom.warmth == 1, "\(outfit.id)")
            } else {
                #expect(outfit.onePiece != nil, "\(outfit.id)")
            }
        }
    }

    @Test func aHotTripStillPacksLongTrousersWhenThereAreNoShorts() {
        let noShorts = Fixtures.closet
            .filter { !($0.category == .bottom && $0.warmth == 1) && $0.category != .onePiece }
        let trip = Fixtures.days(4, weather: Weather(feelsLikeC: 34), occasions: [.casual])
        let result = PackingOptimizer().pack(closet: noShorts, trip: trip)

        #expect(result.uncovered.isEmpty, "\(result.summary)")
        #expect(result.items.contains { $0.category == .bottom })
        #expect(result.tooCold.isEmpty)
    }
}
