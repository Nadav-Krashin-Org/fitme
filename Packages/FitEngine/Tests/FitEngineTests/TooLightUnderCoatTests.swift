import Foundation
import Testing
@testable import FitEngine

/// A warm coat gets a piece of some weight next to it. Nadav (2026-12-18), of an olive camp-collar shirt tagged very
/// light (1) under a padded coat tagged very warm (5): a very warm outer layer should get a mid-weight or heavier
/// piece under it, and swaps follow the same rule. A coat of warmth 4 needs 2 or more next to it, one of 5 needs 3.
/// The piece next to the coat is the mid layer, else the top worn outside, else the one-piece.
struct TooLightUnderCoatTests {
    typealias Worn = LayeredCloset

    static let campShirt = Worn.piece("Olive camp-collar shirt", .top, "#5B6140")
    static let breton = Worn.piece("Breton long sleeve", .top, "#F2F0EA", warmth: 2)
    static let flannel = Worn.piece("Red flannel shirt", .top, "#8B2E2E", warmth: 3)
    static let sweater = Worn.piece("Navy crewneck sweater", .top, "#1F2A44", warmth: 3)
    static let overshirt = Worn.piece("Brown overshirt", .midLayer, "#6B4A32", warmth: 3)
    static let chunkySweater = Worn.piece("Cream chunky sweater", .midLayer, "#EDE6D6", warmth: 4)
    static let paddedCoat = Worn.piece("Black padded coat", .outerwear, "#1B1B1B", warmth: 5)
    static let parka = Worn.piece("Olive parka", .outerwear, "#4B5320", warmth: 4)
    static let fieldJacket = Worn.jacket

    static let veryWarm = OutfitProblem.tooLightUnderCoat(coatWarmth: 5)
    static let rule = Violation.tooLightUnderCoat

    private let generator = OutfitGenerator()

    static func clothes(_ pieces: Item...) -> Outfit {
        Outfit(items: pieces + [Worn.jeans, Worn.sneakers])
    }

    /// Next to the coat, for each kind of stack: the threshold, read off the piece that touches it.
    static func isRefused(_ outfit: Outfit) -> Bool {
        Rules.compositionViolations(of: outfit).contains(rule)
    }

    // MARK: The rule

    /// The outfit he got: refused with its own reason, and by the stylist's composition check.
    @Test func theCampShirtUnderThePaddedCoatIsRefused() {
        let worn = Self.clothes(Self.campShirt, Self.paddedCoat)
        // At 9° it is warm enough (1 + 5 is in the 6–9 the day calls for): only the pairing is wrong.
        #expect(Rules.problems(of: worn, context: Worn.day(.casual, 9)) == [Self.veryWarm])
        #expect(Rules.compositionViolations(of: worn) == [Self.rule])
    }

    /// A dress directly under a very warm coat may be a step lighter than a top: a winter dress under a wool coat.
    @Test(arguments: [
        (coat: 5, next: 3, refused: false, dressRefused: false), (5, 2, true, false), (5, 1, true, true),
        (4, 2, false, false), (4, 1, true, true),
        (3, 1, false, false), (2, 1, false, false),
    ])
    func aWarmCoatNeedsWeightNextToIt(coat: Int, next: Int, refused: Bool, dressRefused: Bool) {
        var jacket = Self.paddedCoat
        jacket.warmth = coat
        var top = Self.campShirt
        top.warmth = next
        #expect(Self.isRefused(Self.clothes(top, jacket)) == refused)
        var dress = Worn.dress
        dress.warmth = next
        #expect(Self.isRefused(Outfit(items: [dress, Worn.sneakers, jacket])) == dressRefused, "a dress under it")
    }

    /// With a mid layer between, the dress isn't next to the coat: a light cardigan over it is judged as any mid
    /// layer, and the dress's own allowance doesn't carry over to it.
    @Test func aCardiganOverADressIsWhatTheCoatSitsOn() {
        var dress = Worn.dress
        dress.warmth = 2
        var cardigan = Worn.cardigan
        cardigan.warmth = 2
        #expect(!Self.isRefused(Outfit(items: [dress, Worn.sneakers, Self.paddedCoat])))
        #expect(Self.isRefused(Outfit(items: [dress, cardigan, Worn.sneakers, Self.paddedCoat])))
        cardigan.warmth = 3
        #expect(!Self.isRefused(Outfit(items: [dress, cardigan, Worn.sneakers, Self.paddedCoat])))
    }

    /// The mid layer is the piece next to the coat, not the top under it.
    @Test func theMidLayerIsWhatTheCoatSitsOn() {
        #expect(!Self.isRefused(Self.clothes(Self.campShirt, Self.overshirt, Self.paddedCoat)))
        #expect(Self.isRefused(Self.clothes(Self.flannel, Worn.cardigan, Self.paddedCoat)))
    }

    /// Of two tops the one worn outside is next to the coat.
    @Test func ofTwoTopsTheOuterIsWhatTheCoatSitsOn() {
        let pair = [Worn.blueOxford, Worn.whiteTee]
        #expect(!Self.isRefused(Outfit(items: pair + [Worn.jeans, Worn.sneakers, Self.parka])))
        #expect(Self.isRefused(Outfit(items: pair + [Worn.jeans, Worn.sneakers, Self.paddedCoat])))
    }

    /// A formal event's tailored jacket under a real coat is the piece next to it, as any mid layer is.
    @Test func aTailoredJacketUnderACoatCountsAsThePieceNextToIt() {
        let blazer = Worn.piece("Navy blazer", .midLayer, "#1F2A44", formality: 4, warmth: 2)
        let shirt = Worn.piece("White dress shirt", .top, "#FFFFFF", formality: 5, warmth: 2)
        var overcoat = Self.paddedCoat
        overcoat.formality = 4
        #expect(Self.isRefused(Outfit(items: [shirt, blazer, Worn.chinos, Worn.loafers, overcoat])))
        overcoat.warmth = 4
        #expect(!Self.isRefused(Outfit(items: [shirt, blazer, Worn.chinos, Worn.loafers, overcoat])))
    }

    // MARK: The search

    /// Never built in the strict pass, on any cold or cool day; the flannel under the same coat is.
    @Test(arguments: [3.0, 9, 13])
    func theStrictPassNeverBuildsIt(feelsLike: Double) {
        let closet = [Self.campShirt, Self.flannel, Worn.jeans, Worn.sneakers, Self.paddedCoat]
        let all = generator.allOutfits(from: closet, context: Worn.day(.casual, feelsLike))
        #expect(!all.contains { Self.isRefused($0.outfit) }, "\(all.map(\.id))")
        #expect(all.contains { $0.outfit.top == Self.flannel && $0.outfit.outerwear == Self.paddedCoat })
    }

    /// An overshirt filed as a mid layer over the camp shirt goes under the padded coat.
    @Test func anOvershirtOverTheCampShirtGoesUnderThePaddedCoat() {
        let closet = [Self.campShirt, Worn.jeans, Worn.sneakers, Self.overshirt, Self.paddedCoat]
        let found = generator.suggest(from: closet, context: Worn.day(.casual, 3))
        #expect(found.contains { $0.outfit.midLayer == Self.overshirt && $0.outfit.outerwear == Self.paddedCoat })
        #expect(found.allSatisfy { !Self.isRefused($0.outfit) && $0.isWarmEnough })
    }

    /// A sweater as the one top at 9°, and a heavier one filed as a mid layer over a tee at 3°: both pass the rules
    /// that make a layer earn its place, and the coat over them is worn.
    @Test func aSweaterUnderThePaddedCoatIsWorn() {
        let single = Self.clothes(Self.sweater, Self.paddedCoat)
        #expect(Rules.isValid(single, context: Worn.day(.casual, 9)))
        let closet = [Self.campShirt, Self.sweater, Worn.jeans, Worn.sneakers, Self.paddedCoat]
        #expect(generator.suggest(from: closet, context: Worn.day(.casual, 9)).contains { $0.outfit == single })

        let stacked = Self.clothes(Worn.whiteTee, Self.chunkySweater, Self.paddedCoat)
        #expect(Rules.isValid(stacked, context: Worn.day(.casual, 3)))
        let layered = [Worn.whiteTee, Worn.jeans, Worn.sneakers, Self.chunkySweater, Self.paddedCoat]
        #expect(generator.suggest(from: layered, context: Worn.day(.casual, 3)).contains { $0.outfit == stacked })
    }

    /// The puffer asked for on a cool and a cold casual day, in a closet of tees, waffle henleys and sweatshirt-weight
    /// mid layers: the coat goes over a mid layer, not straight over a tee. At 9° the coat and a tee alone add up to
    /// the day's warmth, and the mid layer still earns its place: it is what the coat needs under it. Someone who
    /// runs warm dresses 9° as 12°, where coat, sweatshirt and tee are a point warmer than the day allows; the coat
    /// was asked for, and the piece it needs under it comes with it.
    @Test(arguments: [3.0, 9], [TemperatureFeel.average, .runsWarm])
    func aCoatAskedForGoesOverAMidLayer(feelsLike: Double, feel: TemperatureFeel) throws {
        let sweatshirt = Worn.piece("Grey crewneck sweatshirt", .midLayer, "#8E8E8E", warmth: 3)
        let quarterZip = Worn.piece("Navy quarter-zip", .midLayer, "#22304D", warmth: 3)
        let waffle = Worn.piece("Cream waffle henley", .top, "#EDE6D6", warmth: 2)
        let graphicTee = Worn.piece("Black graphic tee", .top, "#111111", formality: 1)
        let closet = [graphicTee, Worn.whiteTee, waffle, sweatshirt, quarterZip, Worn.jeans, Worn.sneakers]
            + [Self.paddedCoat]
        var day = Worn.day(.casual, feelsLike)
        day.profile = StyleProfile(temperatureFeel: feel)
        // Felt below 11°, the stack passes every rule: the sweatshirt is what the coat needs.
        if day.dressingWeather.feelsLikeC < 11 {
            #expect(Rules.isValid(Self.clothes(graphicTee, sweatshirt, Self.paddedCoat), context: day))
        }
        let found = generator.suggest(from: closet, context: day, mustInclude: Self.paddedCoat)
        let best = try #require(found.first)
        #expect(best.outfit.midLayer != nil, "\(best.id)")
        #expect(best.isWarmEnough)
        #expect(found.allSatisfy { !Self.isRefused($0.outfit) }, "\(found.map(\.id))")
    }

    // MARK: When the closet has nothing heavier

    /// Only light tops and a padded coat: the closet still dresses a cold day, warm enough, in the coat. The search
    /// that passes every rule finds nothing; the closest it has is shown.
    @Test(arguments: [3.0, 9, 13])
    func aClosetOfLightTopsAndAPaddedCoatStillDressesACoolDay(feelsLike: Double) {
        let closet = [Self.campShirt, Self.breton, Worn.jeans, Worn.sneakers, Self.paddedCoat]
        let day = Worn.day(.casual, feelsLike)
        #expect(generator.allOutfits(from: closet, context: day).isEmpty)
        let found = generator.suggest(from: closet, context: day)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.outfit.outerwear == Self.paddedCoat && $0.isWarmEnough && $0.standIn == nil })
    }

    /// Only tees and the coat at 3°: too cold whatever is worn, and too light under the coat. The warmest are still
    /// shown, marked not warm enough.
    @Test func onlyTeesAndThePaddedCoatOnAFreezingDayShowTheWarmest() throws {
        let closet = [Self.campShirt, Worn.whiteTee, Worn.jeans, Worn.sneakers, Self.paddedCoat]
        let found = generator.suggest(from: closet, context: Worn.day(.casual, 3))
        let best = try #require(found.first)
        #expect(best.outfit.outerwear == Self.paddedCoat)
        #expect(found.allSatisfy { $0.coldCause == .closet })
    }

    /// A mid layer earns its place under the warm coat only when it makes the pairing right. At 9° the tee under the
    /// padded coat already reaches the day's floor; a sweatshirt (3) between them pairs the coat and stays, a light
    /// half-zip (2) is still too light for it and is a layer the day doesn't need.
    @Test func aMidLayerHasItsPlaceUnderTheCoatOnlyWhenItPairsIt() {
        let weather = Worn.day(.casual, 9).dressingWeather
        let sweatshirt = Worn.piece("Grey crewneck sweatshirt", .midLayer, "#8E8E8E", warmth: 3)
        let halfZip = Worn.piece("Light half-zip", .midLayer, "#555555", warmth: 2)
        #expect(!Rules.hasUnneededLayer(Self.clothes(Worn.whiteTee, sweatshirt, Self.paddedCoat), weather: weather))
        #expect(Rules.hasUnneededLayer(Self.clothes(Worn.whiteTee, halfZip, Self.paddedCoat), weather: weather))
    }

    /// Too cold either way: the warmer outfit that keeps the pairing rule goes. The breton under the parka (6) is a
    /// step warmer than the tee under it (5).
    @Test func ofTooColdOutfitsTheWarmerThatPairsWellIsShown() {
        let closet = [Worn.whiteTee, Self.breton, Worn.jeans, Worn.sneakers, Self.parka]
        let found = generator.suggest(from: closet, context: Worn.day(.casual, 0))
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.outfit.top == Self.breton && !$0.isWarmEnough }, "\(found.map(\.id))")
    }

    /// Too cold either way: warmth comes first, and keeping the pairing rule only settles a tie. The tee under the
    /// parka (5) is a step warmer than anything that pairs well, the tee under the field jacket (4), so it is shown.
    @Test func ofTooColdOutfitsTheWarmestIsShownThoughItPairsBadly() {
        let closet = [Worn.whiteTee, Worn.jeans, Worn.sneakers, Self.parka, Self.fieldJacket]
        let found = generator.suggest(from: closet, context: Worn.day(.casual, 0))
        #expect(found.allSatisfy { !$0.isWarmEnough }, "\(found.map(\.id))")
        #expect(found.contains { $0.outfit.outerwear == Self.parka }, "\(found.map(\.id))")
    }

    /// A day from a cold morning to a warm afternoon: the coat is judged at 8°, the top at 24°. A lighter jacket
    /// over the long sleeve is warm enough, and is worn rather than the padded coat over it.
    @Test func aSwingDayWearsTheLighterJacket() {
        let swing = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 8, dayRange: 8 ... 24),
            date: Worn.date
        )
        let closet = [Worn.whiteTee, Self.breton, Worn.jeans, Worn.sneakers, Self.paddedCoat, Self.fieldJacket]
        let found = generator.suggest(from: closet, context: swing)
        #expect(!found.isEmpty)
        #expect(found.allSatisfy { $0.isWarmEnough && !Self.isRefused($0.outfit) }, "\(found.map(\.id))")
        // With the padded coat its only jacket, the closet still dresses the day in it.
        let onlyPadded = closet.filter { $0 != Self.fieldJacket }
        let padded = generator.suggest(from: onlyPadded, context: swing)
        #expect(padded.contains { $0.outfit.outerwear == Self.paddedCoat && $0.isWarmEnough })
    }

    /// A rainy day whose only coat that keeps rain out is the padded one: it is still worn.
    @Test func aRainyDayKeepsTheWaterResistantCoat() throws {
        var coat = Self.paddedCoat
        coat.waterResistant = true
        let rainy = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 9, precipitationChance: 0.8),
            date: Worn.date
        )
        let found = generator.suggest(
            from: [Self.campShirt, Self.breton, Worn.jeans, Worn.sneakers, coat],
            context: rainy
        )
        let best = try #require(found.first)
        #expect(best.outfit.outerwear == coat && best.isWarmEnough)
    }

    /// A steady 3° formal womenswear day with no trench: the cocktail dress, camel coat and pumps (7, the cold floor)
    /// are still shown, as warm enough. The knit dress is too casual for Formal.
    @Test func aFormalWinterDayInDressesStillWearsTheCamelCoat() throws {
        let closet = WomensCloset.items.filter { $0.id != "Beige trench coat" }
        var day = Fixtures.context(.formal, Weather(feelsLikeC: 3))
        day.profile = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
        let found = generator.suggest(from: closet, context: day)
        let best = try #require(found.first)
        #expect(best.standIn == nil)
        #expect(best.isWarmEnough)
        #expect(best.outfit.outerwear?.id == "Camel wool coat")
        #expect(found.contains { $0.outfit.onePiece?.id == "Black cocktail dress" })
    }

    /// Whatever the weather, a closet of light tops and a padded coat makes an outfit: the jacket is optional.
    @Test func theGapFinderSeesNoGap() {
        let closet = [Self.campShirt, Worn.jeans, Worn.sneakers, Self.paddedCoat]
        #expect(Rules.occasionGap(in: closet, context: Worn.day(.casual, 3)) == nil)
    }
}
