import Foundation
import Testing
@testable import FitEngine

/// Sentences the first version could get wrong, found in review (2026-12-14): each was true of a score and false
/// of the outfit or the day.
extension OutfitReasonsTests {
    static func reasons(_ items: [Item], _ context: OutfitContext) -> [OutfitReason] {
        OutfitScorer.reasons(for: Outfit(items: items), context: context)
    }

    static let hoodie = piece("grey hoodie", .midLayer, "#9A9A9A", warmth: 3)

    /// A run is dressed as for 6° more, and someone who always runs cold as for 6° less. The number said is the
    /// weather's own, so the weather's own must call for the sentence too: no "Light enough for 16°".
    @Test func theWeathersOwnTemperatureMustCallForTheSentenceToo() {
        let tee = Self.piece("running tee", .top, "#2B2B2B", formality: 1, tags: [.sporty])
        let shorts = Self.piece("running shorts", .bottom, "#141414", formality: 1, tags: [.sporty])
        let runners = Self.piece("runners", .shoes, "#F2F2F0", formality: 1, warmth: 2, tags: [.sporty])
        let run = Self.context(.sport, Weather(feelsLikeC: 16))
        let kit = Outfit(items: [tee, shorts, runners])
        #expect(run.dressingWeather.feelsLikeC == 22)
        #expect(OutfitScorer.weatherFit(kit, context: run) == 1)
        #expect(OutfitScorer.weatherReason(kit, context: run) == nil)

        let alwaysCold = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 20),
            date: Fixtures.startDate,
            profile: StyleProfile(temperatureFeel: .runsVeryCold)
        )
        let layered = Outfit(items: [Self.hoodie, Self.whiteTee, Self.jeans, Self.whiteSneakers])
        #expect(alwaysCold.dressingWeather.feelsLikeC == 14)
        #expect(OutfitScorer.weatherFit(layered, context: alwaysCold) == 1)
        #expect(OutfitScorer.weatherReason(layered, context: alwaysCold) == nil)
    }

    /// On a rainy day the shell is there for the rain: it stays on when it warms up, and only the hoodie comes off.
    @Test func aRainJacketIsNeverTheLayerThatComesOff() {
        var shell = Self.piece("rain shell", .outerwear, "#1C2541", warmth: 2)
        shell.waterResistant = true
        var boots = Self.piece("rain boots", .shoes, "#5A3A22", warmth: 3)
        boots.waterResistant = true
        let outfit = Outfit(items: [shell, Self.hoodie, Self.whiteTee, Self.jeans, boots])
        let rainy = Self.context(.casual, Weather(feelsLikeC: 10, precipitationChance: 0.8, dayRange: 10 ... 19))
        #expect(OutfitScorer.weatherReason(outfit, context: rainy) == .warmEnough(
            coolestC: 10,
            comingOff: LayersComingOff(layers: [Self.hoodie], warmestC: 19)
        ))
    }

    /// A warm waterproof coat that stays on for the rain is too much for the day's warm end, so nothing is said
    /// about that end.
    @Test func aRainCoatTooWarmForTheWarmEndLeavesItUnsaid() {
        var coat = Self.piece("waterproof parka", .outerwear, "#1C2541", warmth: 4)
        coat.waterResistant = true
        var boots = Self.piece("rain boots", .shoes, "#5A3A22", warmth: 3)
        boots.waterResistant = true
        let outfit = Outfit(items: [coat, Self.hoodie, Self.whiteTee, Self.jeans, boots])
        let rainy = Self.context(.casual, Weather(feelsLikeC: 10, precipitationChance: 0.8, dayRange: 10 ... 23))
        #expect(OutfitScorer.weatherReason(outfit, context: rainy) == .warmEnough(coolestC: 10, comingOff: nil))
    }

    /// On a day that swings the weather score judges the warm end without the layers, so "light enough" has to
    /// name them as coming off, and isn't said at all beside a jacket that stays on.
    @Test func lightEnoughOnADayThatSwingsNamesEveryLayerAsComingOff() {
        let shorts = Self.piece("navy shorts", .bottom, "#1F2A44", warmth: 1)
        let outfit = Outfit(items: [Self.hoodie, Self.whiteTee, shorts, Self.whiteSneakers])
        let day = Self.context(.casual, Weather(feelsLikeC: 18, dayRange: 18 ... 26))
        #expect(OutfitScorer.weatherReason(outfit, context: day) == .lightEnough(
            warmestC: 26,
            comingOff: LayersComingOff(layers: [Self.hoodie], warmestC: 26)
        ))

        var shell = Self.piece("rain shell", .outerwear, "#1C2541", warmth: 2)
        shell.waterResistant = true
        var dry = Self.whiteSneakers
        dry.waterResistant = true
        let inRain = Outfit(items: [shell, Self.whiteTee, shorts, dry])
        let wet = Self.context(.casual, Weather(feelsLikeC: 18, precipitationChance: 0.8, dayRange: 18 ... 26))
        #expect(OutfitScorer.weatherFit(inRain, context: wet) >= OutfitScorer.strong)
        #expect(OutfitScorer.weatherReason(inRain, context: wet) == nil)
    }

    /// The warmest of a closet with no coat was found with the stated taste set aside, so it isn't said to match it.
    @Test func theWarmestOfAColdClosetIsNotSaidToMatchStatedTaste() {
        let closet = [Self.shirt, Self.whiteTee, Self.jeans, Self.navyChinos, Self.brownShoes, Self.whiteSneakers]
        let context = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 0),
            date: Fixtures.startDate,
            profile: StyleProfile(preferences: StylePreferences(lovedColors: [.white, .navy]))
        )
        let offered = OutfitGenerator().suggest(from: closet, context: context)
        #expect(!offered.isEmpty)
        for scored in offered {
            #expect(scored.coldCause == .closet)
            let reasons = OutfitScorer.reasons(for: scored.outfit, context: context)
            #expect(!reasons.contains {
                if case .statedTaste = $0 {
                    true
                } else {
                    false
                }
            }, "\(scored.id)")
        }
    }

    /// A graphic tee at the smart-casual dress code: the averages are the office's, and the rules keep it out of
    /// one (`Rules.suitsDressCode`).
    @Test func aPieceTheDressCodeRulesOutIsNotDressedRight() {
        var graphic = Self.piece("graphic tee", .top, "#F4F4F2", formality: 3)
        graphic.pattern = .graphic
        let trousers = Self.piece("navy trousers", .bottom, "#1F2A44", formality: 3, warmth: 2)
        let loafers = Self.piece("brown loafers", .shoes, "#5A3A22", formality: 3, warmth: 3)
        let context = Self.context(.work)
        #expect(OutfitScorer.occasionFit([graphic, trousers, loafers], occasion: .work) == 1)
        #expect(!Rules.suitsDressCode(graphic, context: context))
        #expect(!Self.reasons([graphic, trousers, loafers], context).contains(.dressCode(.work)))

        let plain = Self.piece("white polo", .top, "#F4F4F2", formality: 3)
        #expect(Self.reasons([plain, trousers, loafers], context).contains(.dressCode(.work)))
    }

    /// A menswear formal outfit without its jacket: every piece is formal, and the outfit isn't.
    @Test func aFormalOutfitWithoutItsJacketIsNotDressedRight() {
        let shirt = Self.piece("dress shirt", .top, "#F4F4F2", formality: 4)
        let trousers = Self.piece("suit trousers", .bottom, "#1F2A44", formality: 4, warmth: 2)
        let oxfords = Self.piece("black oxfords", .shoes, "#151515", formality: 5, warmth: 3)
        let blazer = Self.piece("navy blazer", .midLayer, "#1C2541", formality: 4, warmth: 2)
        let formal = OutfitContext(
            occasion: .formal,
            date: Fixtures.startDate,
            profile: .wardrobeOnly(.menswear)
        )
        #expect(OutfitScorer.dressCodeReason(Outfit(items: [shirt, trousers, oxfords]), context: formal) == nil)
        #expect(OutfitScorer.dressCodeReason(Outfit(items: [blazer, shirt, trousers, oxfords]), context: formal)
            == .dressCode(.formal))
    }

    /// One tagged piece in a chosen style is the whole of the style score, and no evidence of a classic outfit.
    @Test func oneTaggedPieceIsNotAStyleTheUserChose() {
        let outfit = Outfit(items: [Self.tagged(Self.whiteTee, [.minimal]), Self.navyChinos, Self.whiteSneakers])
        let preferences = StylePreferences(styles: [.minimal])
        #expect(preferences.score(outfit.items) >= OutfitScorer.statedTasteFrom)
        #expect(OutfitScorer.tasteReason(outfit, preferences: preferences) == nil)
    }

    /// "Classic pieces, as you chose" and "All classic pieces" say one thing twice: the taste keeps it.
    @Test func aStyleIsNamedOnce() {
        let pieces = [
            Self.tagged(Self.shirt, [.classic]),
            Self.tagged(Self.navyChinos, [.classic]),
            Self.tagged(Self.brownShoes, [.classic]),
        ]
        let chosen = OutfitContext(
            occasion: .casual,
            date: Fixtures.startDate,
            profile: StyleProfile(preferences: StylePreferences(styles: [.classic]))
        )
        let reasons = Self.reasons(pieces, chosen)
        #expect(reasons.contains(.statedTaste(colors: [], styles: [.classic], fit: nil)))
        #expect(!reasons.contains(.sharedStyle(.classic)))
        #expect(Self.reasons(pieces, Self.context(.casual)).contains(.sharedStyle(.classic)), "nothing chosen")
    }

    // MARK: Final reads

    /// The weather score leaves out the jacket a menswear formal event asks for, and it stays on all the same.
    @Test func nothingIsLightEnoughInASuitJacket() {
        let shirt = Self.piece("dress shirt", .top, "#F4F4F2", formality: 4, warmth: 1)
        let trousers = Self.piece("suit trousers", .bottom, "#1F2A44", formality: 4, warmth: 2)
        let oxfords = Self.piece("black oxfords", .shoes, "#151515", formality: 5, warmth: 3)
        let blazer = Self.piece("navy blazer", .midLayer, "#1C2541", formality: 4, warmth: 2)
        let outfit = Outfit(items: [blazer, shirt, trousers, oxfords])
        let formal = OutfitContext(
            occasion: .formal,
            weather: Weather(feelsLikeC: 28),
            date: Fixtures.startDate,
            profile: .wardrobeOnly(.menswear)
        )
        #expect(OutfitScorer.weatherFit(outfit, context: formal) >= OutfitScorer.strong)
        #expect(OutfitScorer.weatherReason(outfit, context: formal) == nil)
    }

    /// Trousers and shoes are scored at the middle of a day that swings, and the sentence names an end of it: jeans
    /// fine at 27° aren't "light enough for 32°", nor thin chinos fine at 7° "warm enough for 2°".
    @Test func whatStaysOnIsComfortableAtTheTemperatureNamed() {
        let hot = Self.context(.work, Weather(feelsLikeC: 22, dayRange: 22 ... 32))
        let inJeans = Outfit(items: [Self.whiteTee, Self.jeans, Self.whiteSneakers])
        #expect(OutfitScorer.weatherFit(inJeans, context: hot) >= OutfitScorer.strong)
        #expect(OutfitScorer.weatherReason(inJeans, context: hot) == nil)

        let sweater = Self.piece("grey sweater", .midLayer, "#9A9A9A", warmth: 3)
        let layered = Outfit(items: [Self.woolCoat, sweater, Self.shirt, Self.navyChinos, Self.brownShoes])
        let cold = Self.context(.casual, Weather(feelsLikeC: 2, dayRange: 2 ... 12))
        #expect(OutfitScorer.weatherFit(layered, context: cold) >= OutfitScorer.strong)
        #expect(OutfitScorer.weatherReason(layered, context: cold) == nil)
        let inWool = Outfit(items: [Self.woolCoat, sweater, Self.shirt, Self.jeans, Self.brownShoes])
        #expect(OutfitScorer.weatherReason(inWool, context: cold) != nil)
    }

    /// An outfit left without its shoes (deleted since) is not dressed right for anything, and one color with no
    /// shoes, or no top, doesn't run "from top to shoes".
    @Test func anIncompleteOutfitIsNotDressedRightNorOneColorFromTopToShoes() {
        let white = Self.piece("white jeans", .bottom, "#F1F1EE", warmth: 2)
        let context = Self.context(.casual)
        #expect(OutfitScorer.dressCodeReason(Outfit(items: [Self.whiteTee, white]), context: context) == nil)
        #expect(OutfitScorer.colorReason(Outfit(items: [Self.whiteTee, white]), palette: .balanced) == nil)
        #expect(OutfitScorer.colorReason(Outfit(items: [white, Self.whiteSneakers]), palette: .balanced) == nil)
        #expect(OutfitScorer.colorReason(Outfit(items: [Self.whiteTee, Self.navyChinos]), palette: .balanced) != nil)
    }
}
