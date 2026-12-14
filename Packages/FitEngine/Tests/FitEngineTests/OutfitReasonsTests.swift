import Foundation
import Testing
@testable import FitEngine

/// Nadav, 2026-12-14: "a short explanation of each outfit on the outfit screen". Each reason is given only on
/// evidence in the outfit: several scores are high with nothing to go on, and no reason beats a false one.
struct OutfitReasonsTests {
    // MARK: Colors

    @Test func neutralsAndAnAccentAreToldApartInTheOrderWorn() {
        let outfit = Outfit(items: [Self.whiteSneakers, Self.navyChinos, Self.burgundyPolo])
        #expect(OutfitScorer.colorReason(outfit, palette: .balanced) == .colors(
            neutrals: [[Self.navyChinos.colors[0]], [Self.whiteSneakers.colors[0]]],
            accents: [[Self.burgundyPolo.colors[0]]]
        ))
    }

    @Test func neutralsAloneAndOneColorHeadToToeAreSaidAsTheyAre() {
        let neutrals = Outfit(items: [Self.whiteTee, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.colorReason(neutrals, palette: .balanced) == .colors(
            neutrals: [[Self.whiteTee.colors[0], Self.whiteSneakers.colors[0]], [Self.navyChinos.colors[0]]],
            accents: []
        ))
        let white = Self.piece("white jeans", .bottom, "#F1F1EE", warmth: 2)
        let tonal = Outfit(items: [Self.whiteTee, white, Self.whiteSneakers])
        #expect(OutfitScorer.colorReason(tonal, palette: .balanced)
            == .colors(neutrals: [[Self.whiteTee, white, Self.whiteSneakers].map { $0.colors[0] }], accents: []))
    }

    /// With no colors measured the color score is 0.95 for nothing; with some, the rest would be called one color.
    @Test func noColorReasonWithoutAColorOnEveryPiece() {
        var bare = [Self.whiteTee, Self.navyChinos, Self.whiteSneakers]
        for index in bare.indices {
            bare[index].colors = []
        }
        #expect(OutfitScorer.colorHarmony(Outfit(items: bare)) == 0.95)
        #expect(OutfitScorer.colorReason(Outfit(items: bare), palette: .balanced) == nil)

        var unmeasured = Self.navyChinos
        unmeasured.colors = []
        let partly = Outfit(items: [Self.whiteTee, unmeasured, Self.whiteSneakers])
        #expect(OutfitScorer.colorHarmony(partly) >= OutfitScorer.strong)
        #expect(OutfitScorer.colorReason(partly, palette: .balanced) == nil)
    }

    @Test func noColorReasonWhenTheScorerCountedSomethingAgainstTheColors() {
        let black = Self.piece("black tee", .top, "#141414")
        let navyWithBlack = Outfit(items: [black, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.colorReason(navyWithBlack, palette: .balanced) == nil, "navy with black")

        let jacket = Self.piece("olive jacket", .outerwear, "#5A5F3C", warmth: 3)
        let grey = Self.piece("grey trainers", .shoes, "#8C8C8C", warmth: 2)
        let busy = Outfit(items: [jacket, Self.whiteTee, Self.navyChinos, grey])
        #expect(OutfitScorer.colorHarmony(busy) >= OutfitScorer.strong, "four neutrals still score well")
        #expect(OutfitScorer.colorReason(busy, palette: .balanced) == nil, "more than three colors is busy")

        // Light blue over khaki at the same lightness: both neutrals, so every pair is fine, and muddy together.
        let lightBlue = Self.piece("light blue shirt", .top, "#9DB8D9")
        let khaki = Self.piece("khaki chinos", .bottom, "#C2AE85", warmth: 2)
        let muddy = Outfit(items: [lightBlue, khaki, Self.whiteSneakers])
        #expect(OutfitScorer.isMuddy(muddy))
        #expect(OutfitScorer.colorHarmony(muddy) >= OutfitScorer.strong, "one cost leaves the score high")
        #expect(OutfitScorer.colorReason(muddy, palette: .balanced) == nil, "a muddy pair")

        let chambray = Self.piece("chambray shirt", .top, "#5F7FA3", fabric: .denim)
        let jeans = Self.piece("mid jeans", .bottom, "#5B7A9D", warmth: 2, fabric: .denim)
        let washes = Outfit(items: [chambray, jeans, Self.whiteSneakers])
        #expect(OutfitScorer.hasMatchingWashes(washes))
        #expect(OutfitScorer.colorReason(washes, palette: .balanced) == nil, "denim in matching washes")

        let accented = Outfit(items: [Self.burgundyPolo, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.colorReason(accented, palette: .balanced) != nil)
        #expect(OutfitScorer.colorReason(accented, palette: .neutral) == nil, "an accent on a neutral-mood day")
    }

    // MARK: Weather

    @Test func warmEnoughIsSaidForTheCoolestPartOfADayThatNeedsWarmth() {
        let outfit = Outfit(items: [Self.woolCoat, Self.shirt, Self.jeans, Self.brownShoes])
        let steady = Self.context(.casual, Weather(feelsLikeC: 9))
        #expect(OutfitScorer.weatherReason(outfit, context: steady) == .warmEnough(coolestC: 9, comingOff: nil))

        let swinging = Self.context(.casual, Weather(feelsLikeC: 9, dayRange: 9 ... 19))
        #expect(OutfitScorer.weatherReason(outfit, context: swinging) == .warmEnough(
            coolestC: 9,
            comingOff: LayersComingOff(layers: [Self.woolCoat], warmestC: 19)
        ))
    }

    /// The weather score checks that what stays on isn't too warm for the warm end, not that it is enough there: at
    /// 16° a shirt alone is a step short, so the coat isn't said to come off.
    @Test func aLayerIsNotSaidToComeOffWhenWhatIsLeftIsTooLittle() {
        let outfit = Outfit(items: [Self.woolCoat, Self.shirt, Self.jeans, Self.brownShoes])
        let context = Self.context(.casual, Weather(feelsLikeC: 9, dayRange: 9 ... 16))
        #expect(OutfitScorer.weatherReason(outfit, context: context) == .warmEnough(coolestC: 9, comingOff: nil))
    }

    /// The dress code's jacket is worn whatever the weather; only the coat over it comes off.
    @Test func aJacketTheDressCodeAsksForStaysOn() {
        let blazer = Self.piece("navy blazer", .midLayer, "#1F2A44", formality: 4, warmth: 2)
        let dressShirt = Self.piece("white dress shirt", .top, "#F4F4F2", formality: 4, warmth: 2)
        let trousers = Self.piece("grey wool trousers", .bottom, "#77777A", formality: 4, warmth: 3)
        let oxfords = Self.piece("black oxfords", .shoes, "#141414", formality: 4, warmth: 3)
        let context = Self.context(.formal, Weather(feelsLikeC: 12, dayRange: 12 ... 20))
        let suited = Outfit(items: [blazer, dressShirt, trousers, oxfords])
        #expect(OutfitScorer.weatherReason(suited, context: context) == .warmEnough(coolestC: 12, comingOff: nil))
    }

    @Test func noWeatherReasonForAnOutfitShortOfTheDaysWarmth() {
        let fleece = Self.piece("fleece", .midLayer, "#55606B", warmth: 3)
        let stepShort = Outfit(items: [fleece, Self.shirt, Self.jeans, Self.brownShoes])
        let context = Self.context(.casual, Weather(feelsLikeC: 9))
        #expect(Rules.isValid(stepShort, context: context), "a step short is still suggested")
        #expect(OutfitScorer.weatherReason(stepShort, context: context) == nil)
    }

    /// The warmest a closet has on a day too cold for it is offered all the same (`ColdCause`); it is never called
    /// warm enough, whatever else is said about it.
    @Test func theWarmestOfAClosetWithNoCoatIsNeverCalledWarmEnough() {
        let closet = [Self.shirt, Self.whiteTee, Self.jeans, Self.navyChinos, Self.brownShoes, Self.whiteSneakers]
        let context = Self.context(.casual, Weather(feelsLikeC: 0))
        let offered = OutfitGenerator().suggest(from: closet, context: context)
        #expect(!offered.isEmpty)
        for scored in offered {
            #expect(scored.coldCause == .closet)
            let reasons = OutfitScorer.reasons(for: scored.outfit, context: context)
            #expect(!reasons.contains {
                if case .warmEnough = $0 {
                    true
                } else {
                    false
                }
            }, "\(scored.id)")
        }
    }

    @Test func lightEnoughIsSaidOnAHotDayAndNothingOnAMildOne() {
        let shorts = Self.piece("navy shorts", .bottom, "#1F2A44", warmth: 1)
        let sandals = Self.piece("brown sandals", .shoes, "#6B4A2F", warmth: 1)
        let summer = Outfit(items: [Self.whiteTee, shorts, sandals])
        let hot = Self.context(.casual, Weather(feelsLikeC: 31))
        #expect(OutfitScorer.weatherReason(summer, context: hot) == .lightEnough(warmestC: 31, comingOff: nil))

        let trousers = Outfit(items: [Self.whiteTee, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.weatherReason(trousers, context: hot) == nil, "long trousers where shorts would do")

        let mild = Self.context(.casual, Weather(feelsLikeC: 20))
        let everyday = Outfit(items: [Self.shirt, Self.navyChinos, Self.whiteSneakers])
        #expect(OutfitScorer.weatherFit(everyday, context: mild) == 1)
        #expect(OutfitScorer.weatherReason(everyday, context: mild) == nil, "nothing worth saying at 20°")
    }

    /// Someone who runs warm is dressed as for 3° more; the temperature said is the weather's own (the forecast, or
    /// what the slider on Today was set to), which is what the screen shows.
    @Test func theTemperatureSaidIsTheWeathersOwnNotTheOneDressedFor() {
        let hoodie = Self.piece("grey hoodie", .midLayer, "#9A9A9A", warmth: 3)
        let outfit = Outfit(items: [hoodie, Self.whiteTee, Self.jeans, Self.whiteSneakers])
        let profile = StyleProfile(temperatureFeel: .runsWarm)
        let context = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 12),
            date: Fixtures.startDate,
            profile: profile
        )
        #expect(context.dressingWeather.feelsLikeC == 15)
        #expect(OutfitScorer.weatherReason(outfit, context: context) == .warmEnough(coolestC: 12, comingOff: nil))
    }

    // MARK: All together

    /// Six reasons hold for this outfit, in the order they are always given in; the first three are the ones said.
    @Test func atMostThreeReasonsMostTellingFirstAndNoneTwice() {
        let pieces = [
            Self.tagged(Self.woolCoat, [.classic]),
            Self.tagged(Self.shirt, [.classic]),
            Self.tagged(Self.navyChinos, [.classic]),
            Self.tagged(Self.brownShoes, [.classic]),
        ]
        let outfit = Outfit(items: pieces)
        let profile = StyleProfile(preferences: StylePreferences(lovedColors: [.navy]))
        let context = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 9),
            date: Fixtures.startDate,
            profile: profile
        )
        #expect(OutfitScorer.styleReason(outfit, context: context) == .sharedStyle(.classic))
        #expect(OutfitScorer.dressCodeReason(outfit, context: context) == .dressCode(.casual))
        #expect(OutfitScorer.shoesReason(outfit, context: context) == .shoesGoWith(Self.navyChinos))

        let reasons = OutfitScorer.reasons(for: outfit, context: context)
        #expect(Array(reasons.prefix(OutfitScorer.mostReasons)) == [
            .colors(
                neutrals: [
                    [Self.woolCoat.colors[0], Self.navyChinos.colors[0]], [Self.shirt.colors[0]],
                    [Self.brownShoes.colors[0]],
                ],
                accents: []
            ),
            .warmEnough(coolestC: 9, comingOff: nil),
            .statedTaste(colors: [.navy], styles: [], fit: nil),
        ])
        #expect(Array(reasons.dropFirst(3)) == [
            .sharedStyle(.classic), .dressCode(.casual), .shoesGoWith(Self.navyChinos),
        ])
        // However the pieces are handed over: an outfit keeps them in the order worn.
        for order in [[3, 2, 1, 0], [2, 0, 3, 1], [1, 3, 0, 2]] {
            #expect(OutfitScorer.reasons(for: Outfit(items: order.map { pieces[$0] }), context: context) == reasons)
        }
    }

    /// A saved or worn outfit, or one from the chat, has no day: nothing is said about weather, an occasion or
    /// taste, only about its colors.
    @Test func withoutADayOnlyTheColorsAreJudged() {
        let outfit = Outfit(items: [
            Self.tagged(Self.woolCoat, [.classic]),
            Self.tagged(Self.shirt, [.classic]),
            Self.tagged(Self.navyChinos, [.classic]),
            Self.tagged(Self.brownShoes, [.classic]),
        ])
        #expect(OutfitScorer.reasons(for: outfit, context: nil) == [.colors(
            neutrals: [
                [Self.woolCoat.colors[0], Self.navyChinos.colors[0]], [Self.shirt.colors[0]],
                [Self.brownShoes.colors[0]],
            ],
            accents: []
        )])
        var bare = outfit.items
        for index in bare.indices {
            bare[index].colors = []
        }
        #expect(OutfitScorer.reasons(for: Outfit(items: bare), context: nil).isEmpty)
    }

    /// Every score at its default: no colors measured, no tags, no shoes, a mild day, nothing stated.
    @Test func anOutfitWithNothingToGoOnHasNoReasons() {
        var top = Self.shirt
        var bottom = Self.jeans
        top.colors = []
        bottom.colors = []
        bottom.formality = 4
        let outfit = Outfit(items: [top, bottom])
        let breakdown = OutfitScorer().score(outfit, context: Self.context(.casual))
        #expect(breakdown.color == 0.95)
        #expect(breakdown.style == 1)
        #expect(breakdown.shoes == 1)
        #expect(breakdown.weather == 1)
        #expect(OutfitScorer.reasons(for: outfit, context: Self.context(.casual)).isEmpty)
    }
}

// MARK: Pieces

extension OutfitReasonsTests {
    static func context(_ occasion: Occasion, _ weather: Weather = .mild) -> OutfitContext {
        OutfitContext(occasion: occasion, weather: weather, date: Fixtures.startDate)
    }

    static func piece(
        _ id: String,
        _ category: ItemCategory,
        _ hex: String,
        formality: Int = 2,
        warmth: Int = 1,
        tags: Set<StyleTag> = [],
        fit: Fit = .regular,
        fabric: Fabric? = nil
    ) -> Item {
        var item = makeItem(id, category, [hex], formality: formality, warmth: warmth, fit: fit)
        item.styleTags = tags
        item.fabric = fabric
        return item
    }

    static func tagged(_ item: Item, _ tags: Set<StyleTag>) -> Item {
        var tagged = item
        tagged.styleTags = tags
        return tagged
    }

    static let whiteTee = piece("white tee", .top, "#F4F4F2")
    static let shirt = piece("white shirt", .top, "#F4F4F2", warmth: 2)
    static let burgundyPolo = piece("burgundy polo", .top, "#6B1F2A")
    static let navyChinos = piece("navy chinos", .bottom, "#1F2A44", warmth: 2)
    static let jeans = piece("dark jeans", .bottom, "#27324A", warmth: 3)
    static let whiteSneakers = piece("white sneakers", .shoes, "#F2F2F0", warmth: 2)
    static let brownShoes = piece("brown derbies", .shoes, "#5A3A22", warmth: 3)
    static let woolCoat = piece("navy wool coat", .outerwear, "#1C2541", warmth: 4)
}
