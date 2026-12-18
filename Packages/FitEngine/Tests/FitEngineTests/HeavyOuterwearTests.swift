import Foundation
import Testing
@testable import FitEngine

/// A heavy coat on a mild day. The demo closet's Today led with a white tee under the black puffer on a day of
/// 15–22°, as a great match: the warmth added up (1 + 5 is inside the 4–7 the coolest part calls for), and nothing
/// judged the puffer itself. Heavy outerwear now has a ceiling it is comfortable up to, and loses ground past it.
/// Never a rule: a closet whose only jacket is a puffer still dresses a cool day, and a puffer asked for is worn.
struct HeavyOuterwearTests {
    // The demo closet's pieces, with its ids and tags.
    static let tee = piece("t01", "White crew tee", .top, ["#F5F5F2"], warmth: 1, styles: [.minimal], fabric: .cotton)
    static let breton: Item = {
        var item = piece(
            "t05",
            "Breton stripe long-sleeve tee",
            .top,
            [],
            warmth: 2,
            styles: [.classic],
            fabric: .cotton
        )
        item.colors = [ItemColor(hex: "#F2F0EA", proportion: 0.6), ItemColor(hex: "#1F2A44", proportion: 0.4)]
        item.pattern = .stripe
        return item
    }()

    static let jeans = piece("b02", "Light wash jeans", .bottom, ["#8FA9C7"], warmth: 3, fit: .relaxed, fabric: .denim)
    static let sneakers = piece(
        "s01", "White leather sneakers", .shoes, ["#F4F4F2"], warmth: 2, styles: [.minimal], fabric: .leather
    )
    static let denimJacket = piece("o01", "Denim jacket", .outerwear, ["#4F6E92"], warmth: 2, fabric: .denim)
    static let puffer: Item = {
        var item = piece(
            "o05", "Black puffer jacket", .outerwear, ["#121212"], warmth: 5, fit: .relaxed, styles: [.street],
            fabric: .technical
        )
        item.waterResistant = true
        return item
    }()

    static let base = [tee, breton, jeans, sneakers]
    /// Feels 18° now, 15° at the coolest and 22° at the warmest: the demo's day.
    static let mildDay = Fixtures.context(.casual, Weather(feelsLikeC: 18, dayRange: 15 ... 22))

    private static func piece(
        _ id: String,
        _ name: String,
        _ category: ItemCategory,
        _ hexes: [String],
        warmth: Int,
        fit: Fit = .regular,
        styles: Set<StyleTag> = [],
        fabric: Fabric? = nil
    ) -> Item {
        Item(
            id: id, name: name, category: category, colors: hexes.map { ItemColor(hex: $0) }, formality: 2,
            warmth: warmth, fit: fit, styleTags: styles, fabric: fabric
        )
    }

    private static func steady(_ feelsLike: Double, rain: Double = 0) -> OutfitContext {
        Fixtures.context(.casual, Weather(feelsLikeC: feelsLike, precipitationChance: rain))
    }

    private static func outfit(_ top: Item, _ jacket: Item) -> Outfit {
        Outfit(items: [top, jeans, sneakers, jacket])
    }

    // MARK: The mild day

    /// Outfits that score the same take turns by the day, and before the ceiling these two did: the tee under the
    /// puffer led on some days and the long sleeve under the denim jacket on others. So a week of the same weather.
    @Test(arguments: 0 ..< 7)
    func aMildDayWearsTheDenimJacketNotThePuffer(daysLater: Int) throws {
        var day = Self.mildDay
        day.date = Fixtures.startDate.addingTimeInterval(Double(daysLater) * 86400)
        let closet = Self.base + [Self.denimJacket, Self.puffer]
        let best = try #require(OutfitGenerator().suggest(from: closet, context: day).first)
        #expect(best.outfit.outerwear == Self.denimJacket, "\(best.id)")
    }

    @Test func aTeeUnderAPufferOnAMildDayIsNotAGreatMatch() {
        let breakdown = OutfitScorer().score(Self.outfit(Self.tee, Self.puffer), context: Self.mildDay)
        let scored = ScoredOutfit(outfit: Self.outfit(Self.tee, Self.puffer), breakdown: breakdown)
        #expect(isClose(breakdown.weather, 0.2))
        #expect(scored.rating < .great, "\(scored.score)")
    }

    // MARK: The ceiling

    @Test(arguments: [
        (warmth: 5, coolestC: 8.0, left: 1.0), (5, 10, 1), (5, 12, 0.7), (5, 14, 0.7), (5, 15, 0.2),
        (4, 14, 1), (4, 15, 0.7),
        (3, 15, 1), (2, 15, 1),
    ])
    func heavyOuterwearLosesGroundPastItsCeiling(warmth: Int, coolestC: Double, left: Double) {
        var coat = Self.puffer
        coat.warmth = warmth
        let fit = OutfitScorer.weatherFit(Self.outfit(Self.breton, coat), context: Self.steady(coolestC))
        #expect(isClose(fit, left), "warmth \(warmth) at \(coolestC)°: \(fit)")
    }

    @Test func theCeilingIsJudgedAtTheCoolestPartOfTheDay() {
        let outfit = Self.outfit(Self.tee, Self.puffer)
        let coolMorning = Fixtures.context(.casual, Weather(feelsLikeC: 14, dayRange: 9 ... 16))
        #expect(isClose(OutfitScorer.weatherFit(outfit, context: Self.mildDay), 0.2))
        #expect(isClose(OutfitScorer.weatherFit(outfit, context: coolMorning), 1))
    }

    /// Rain makes a cool day feel colder: a coat that keeps it out is comfortable 4° higher, and only that coat.
    @Test(arguments: [
        (waterResistant: true, coolestC: 14.0, left: 1.0), (true, 15, 0.7), (false, 12, 0.7), (false, 15, 0.2),
    ])
    func aCoatThatKeepsRainOutIsComfortableHigherOnARainyDay(waterResistant: Bool, coolestC: Double, left: Double) {
        var coat = Self.puffer
        coat.waterResistant = waterResistant
        let outfit = Self.outfit(Self.breton, coat)
        let rainy = Self.steady(coolestC, rain: 0.8)
        let fit = OutfitScorer.heavyOuterwearFit(coat, weather: rainy.dressingWeather)
        #expect(isClose(fit, left), "\(fit)")
        // In the outfit's weather score, beside what the rain itself costs (sneakers, or no cover at all).
        let cover = OutfitScorer.rainCover(outfit, feelsLike: coolestC)
        #expect(isClose(OutfitScorer.weatherFit(outfit, context: rainy), cover * left))
    }

    @Test func aHeavyMidLayerHasNoCeiling() {
        var fleece = Self.puffer
        fleece.category = .midLayer
        let outfit = Self.outfit(Self.breton, fleece)
        #expect(isClose(OutfitScorer.weatherFit(outfit, context: Self.steady(15)), 1))
    }

    @Test func aPufferScoresAsBeforeOnAColdDay() {
        let cold = Self.steady(8)
        let scorer = OutfitScorer()
        // Pinned on the code before the ceiling.
        #expect(isClose(scorer.score(Self.outfit(Self.tee, Self.puffer), context: cold).total, 100))
        #expect(isClose(scorer.score(Self.outfit(Self.breton, Self.puffer), context: cold).total, 93.04136253041362))
    }

    // MARK: Still worn when it is the one to wear

    @Test func aPufferAskedForOnAMildDayStillGetsOutfits() {
        let closet = Self.base + [Self.denimJacket, Self.puffer]
        let found = OutfitGenerator().suggest(from: closet, context: Self.mildDay, mustInclude: Self.puffer)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.outfit.outerwear == Self.puffer && $0.isWarmEnough })
    }

    @Test(arguments: [12.0, 15])
    func aClosetWhoseOnlyJacketIsAPufferStillDressesACoolDay(feelsLike: Double) throws {
        let found = OutfitGenerator().suggest(from: Self.base + [Self.puffer], context: Self.steady(feelsLike))
        let best = try #require(found.first)
        #expect(best.outfit.outerwear == Self.puffer, "\(best.id)")
        #expect(best.isWarmEnough)
    }

    /// A trip of cool days whose only jacket is a puffer is covered, every day warm enough. Until 2026-12-18 this
    /// asked for the puffer to be packed, which it was over the navy long sleeve (2). Since a very warm coat needs a
    /// medium (3) piece or heavier next to it (`Rules.isTooLightUnderCoat`), the tee under the long sleeve covers
    /// these days without it; what's asked now is that no day wears the puffer over a piece lighter than 3.
    @Test func aTripOfCoolDaysIsCoveredWithoutThePufferOverALightPiece() {
        let closet = Self.base + [
            Self.puffer,
            makeItem("grey tee", .top, ["#9A9A9A"]),
            makeItem("navy long sleeve", .top, ["#1F2A44"], warmth: 2),
            makeItem("chinos", .bottom, ["#E3D5BC"], warmth: 2),
        ]
        let trip = [12.0, 13, 14, 15].enumerated().map { index, feelsLike in
            TripDay(
                date: Fixtures.startDate.addingTimeInterval(Double(index) * 86400),
                weather: Weather(feelsLikeC: feelsLike),
                occasions: [.casual]
            )
        }
        let result = PackingOptimizer().pack(closet: closet, trip: trip)

        #expect(result.uncovered.isEmpty, "\(result.summary)")
        for assignment in result.assignments {
            #expect(assignment.outfit?.isWarmEnough == true, "\(assignment.outfit?.id ?? "-")")
            #expect(
                assignment.outfit.map { Rules.isTooLightUnderCoat($0.outfit) } == false,
                "\(assignment.outfit?.id ?? "-")"
            )
        }
    }

    // MARK: Rain

    @Test func aRainyMildDayWearsTheShellNotThePuffer() throws {
        var shell = Self.piece(
            "o06", "Navy rain shell", .outerwear, ["#1F2B48"], warmth: 2, styles: [.sporty, .outdoor],
            fabric: .technical
        )
        shell.waterResistant = true
        let found = OutfitGenerator().suggest(
            from: Self.base + [shell, Self.puffer], context: Self.steady(15, rain: 0.8)
        )
        let best = try #require(found.first)
        #expect(best.outfit.outerwear == shell, "\(best.id)")
    }

    // MARK: Womenswear

    private static func womens(_ occasion: Occasion, _ feelsLike: Double, wearing id: String? = nil) -> [ScoredOutfit] {
        var context = Fixtures.context(occasion, Weather(feelsLikeC: feelsLike))
        context.profile = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
        let asked = id.flatMap { id in WomensCloset.items.first { $0.id == id } }
        return OutfitGenerator().suggest(from: WomensCloset.items, context: context, mustInclude: asked)
    }

    /// The best outfit with each coat, asked for by name: a coat that merely went missing from the suggestions
    /// wouldn't show which of the two the day prefers.
    @Test(arguments: [Occasion.date, .formal])
    func theWoolCoatLosesToTheTrenchOnAMildDay(occasion: Occasion) throws {
        let trench = try #require(Self.womens(occasion, 15, wearing: "Beige trench coat").map(\.score).max())
        let woolCoat = try #require(Self.womens(occasion, 15, wearing: "Camel wool coat").map(\.score).max())
        #expect(trench > woolCoat, "trench \(trench), wool coat \(woolCoat)")
    }

    /// Where it led before the ceiling: an evening out at 8°.
    @Test(arguments: [Occasion.date, .formal])
    func theWoolCoatStillLeadsOnAColdEvening(occasion: Occasion) {
        #expect(Self.womens(occasion, 8).first?.outfit.outerwear?.id == "Camel wool coat")
    }

    // MARK: What the outfit screen says

    @Test func theDenimJacketOutfitStillSaysItIsWarmEnough() {
        let outfit = Self.outfit(Self.breton, Self.denimJacket)
        #expect(OutfitScorer.weatherReason(outfit, context: Self.mildDay) == .warmEnough(
            coolestC: 15,
            comingOff: LayersComingOff(layers: [Self.denimJacket], warmestC: 22)
        ))
    }

    @Test func aPufferPastItsCeilingIsNotSaidToSuitTheWeather() {
        let outfit = Self.outfit(Self.tee, Self.puffer)
        #expect(OutfitScorer.weatherReason(outfit, context: Self.mildDay) == nil)
        #expect(OutfitScorer.weatherReason(outfit, context: Self.steady(8)) != nil)
    }
}
