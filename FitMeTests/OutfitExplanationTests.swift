import FitEngine
import Foundation
import Testing
@testable import FitMe

/// Nadav, 2026-12-14: "a short explanation of each outfit on the outfit screen". The engine says what is true of an
/// outfit; these are the words for it, two sentences at most.
@MainActor
struct OutfitExplanationTests {
    private static func piece(
        _ name: String,
        _ category: ItemCategory,
        _ hex: String,
        warmth: Int = 2,
        tags: Set<StyleTag> = []
    ) -> Item {
        Item(
            id: name,
            name: name,
            category: category,
            colors: [ItemColor(hex: hex)],
            formality: 2,
            warmth: warmth,
            styleTags: tags
        )
    }

    private static let coat = piece("Navy Wool Coat", .outerwear, "#1C2541", warmth: 4, tags: [.classic])
    private static let hoodie = piece("Grey Hoodie", .midLayer, "#9A9A9A", warmth: 3)
    private static let shirt = piece("White shirt", .top, "#F4F4F2", tags: [.classic])
    private static let chinos = piece("Navy Chinos", .bottom, "#1F2A44", tags: [.classic])
    private static let shoes = piece("Brown derbies", .shoes, "#5A3A22", warmth: 3, tags: [.classic])

    private static let navy = ItemColor(hex: "#1F2A44")
    private static let white = ItemColor(hex: "#F4F4F2")
    private static let brown = ItemColor(hex: "#5A3A22")
    private static let darkRed = ItemColor(hex: "#6B1F2A")
    private static let orange = ItemColor(hex: "#E07B1F")

    private func clause(_ reason: OutfitReason, in unit: TemperatureUnit = .celsius) -> String? {
        OutfitExplanation.clause(for: reason, unit: unit)
    }

    // MARK: Each reason

    @Test func colorsAreSaidAsABaseAndItsAccents() {
        #expect(clause(.colors(neutrals: [[Self.navy], [Self.white]], accents: [[Self.darkRed]]))
            == "Navy and white with a dark red accent")
        #expect(clause(.colors(neutrals: [[Self.navy]], accents: [[Self.orange]])) == "Navy with an orange accent")
        #expect(clause(.colors(neutrals: [[Self.navy]], accents: [[Self.darkRed], [Self.orange]]))
            == "Navy with dark red and orange accents")
        #expect(clause(.colors(neutrals: [[Self.navy], [Self.white]], accents: []))
            == "Navy and white go together easily")
        #expect(clause(.colors(neutrals: [[Self.navy], [Self.white], [Self.brown]], accents: []))
            == "Navy, white, and dark brown go together easily")
        #expect(clause(.colors(neutrals: [[Self.white]], accents: [])) == "White from top to shoes")
        #expect(clause(.colors(neutrals: [], accents: [[Self.darkRed], [Self.orange]]))
            == "Dark red and orange go together")
    }

    /// Shades the engine counts as one color are said once when the pieces' rows give them one name. When the rows
    /// give them two, or give one name to two of the engine's colors, there is no true way to say it.
    @Test func aColorIsNamedOnlyWhenTheEngineAndTheRowsAgree() {
        let offWhite = ItemColor(hex: "#F1F1EE")
        #expect(clause(.colors(neutrals: [[Self.white, offWhite]], accents: [])) == "White from top to shoes")
        #expect(clause(.colors(neutrals: [[Self.white, Self.navy]], accents: [])) == nil)
        #expect(clause(.colors(neutrals: [[Self.navy], [Self.white], [offWhite]], accents: [])) == nil)
        #expect(clause(.colors(neutrals: [[Self.navy], [Self.orange]], accents: [[Self.orange]])) == nil)
    }

    @Test func theWeatherIsSaidInTheUnitTheScreenShows() {
        #expect(clause(.warmEnough(coolestC: 9, comingOff: nil)) == "Warm enough for 9°")
        #expect(clause(.warmEnough(coolestC: 9, comingOff: nil), in: .fahrenheit) == "Warm enough for 48°")
        #expect(clause(.lightEnough(warmestC: 31, comingOff: nil)) == "Light enough for 31°")
        #expect(clause(.lightEnough(warmestC: 31, comingOff: nil), in: .fahrenheit) == "Light enough for 88°")
    }

    @Test func layersThatComeOffAreNamed() {
        let one = LayersComingOff(layers: [Self.coat], warmestC: 19)
        #expect(clause(.warmEnough(coolestC: 9, comingOff: one))
            == "Warm enough for 9°, and for 19° without the Navy Wool Coat")
        let two = LayersComingOff(layers: [Self.hoodie, Self.coat], warmestC: 19)
        #expect(clause(.warmEnough(coolestC: 9, comingOff: two), in: .fahrenheit)
            == "Warm enough for 48°, and for 66° without the Grey Hoodie and Navy Wool Coat")
        let hoodie = LayersComingOff(layers: [Self.hoodie], warmestC: 26)
        #expect(clause(.lightEnough(warmestC: 26, comingOff: hoodie))
            == "Light enough for 26° without the Grey Hoodie")
    }

    @Test func statedTasteNamesWhatWasStated() {
        #expect(clause(.statedTaste(colors: [.navy], styles: [], fit: nil)) == "Navy, as you chose in Your style")
        #expect(clause(.statedTaste(colors: [.navy], styles: [.classic], fit: nil))
            == "Navy and classic pieces, as you chose in Your style")
        #expect(clause(.statedTaste(colors: [.navy, .charcoal], styles: [.minimal, .classic], fit: .relaxed))
            == "Navy, dark grey, minimal pieces, classic pieces, and a relaxed cut, as you chose in Your style")
        #expect(clause(.statedTaste(colors: [], styles: [], fit: .fitted))
            == "A fitted cut, as you chose in Your style")
    }

    @Test func stylesDressCodeAndShoes() {
        #expect(clause(.sharedStyle(.classic)) == "All classic pieces")
        #expect(clause(.stylesThatMix(.minimal, .classic)) == "Minimal and classic pieces, which mix well")
        #expect(clause(.dressCode(.work)) == "Dressed right for work")
        #expect(clause(.dressCode(.casual)) == "Dressed right for a casual day")
        #expect(clause(.shoesGoWith(Self.chinos)) == "Shoes that go with the Navy Chinos")
        for occasion in Occasion.allCases {
            #expect(clause(.dressCode(occasion))?.hasPrefix("Dressed right for ") == true)
        }
    }

    // MARK: Sentences

    @Test func oneOrTwoReasonsAreASentenceEach() {
        let colors = OutfitReason.colors(neutrals: [[Self.navy], [Self.white]], accents: [])
        #expect(OutfitExplanation.text(for: [], unit: .celsius) == nil)
        #expect(OutfitExplanation.text(for: [colors], unit: .celsius) == "Navy and white go together easily.")
        #expect(OutfitExplanation.text(for: [colors, .warmEnough(coolestC: 9, comingOff: nil)], unit: .celsius)
            == "Navy and white go together easily. Warm enough for 9°.")
    }

    /// Three reasons are still two sentences: the weather keeps one to itself, wherever it comes. The two that
    /// share one are joined by a single ";", and no sentence has a colon.
    @Test func threeReasonsAreTwoSentences() {
        let colors = OutfitReason.colors(neutrals: [[Self.navy], [Self.white]], accents: [[Self.darkRed]])
        let weather = OutfitReason.warmEnough(
            coolestC: 9,
            comingOff: LayersComingOff(layers: [Self.coat], warmestC: 19)
        )
        let taste = OutfitReason.statedTaste(colors: [.navy], styles: [.classic], fit: nil)
        let texts = [
            OutfitExplanation.text(for: [colors, weather, taste], unit: .celsius),
            OutfitExplanation.text(for: [weather, taste, .dressCode(.work)], unit: .celsius),
            OutfitExplanation.text(for: [colors, .sharedStyle(.classic), .dressCode(.work)], unit: .celsius),
        ]
        #expect(texts == [
            "Navy and white with a dark red accent; navy and classic pieces, as you chose in Your style. "
                + "Warm enough for 9°, and for 19° without the Navy Wool Coat.",
            "Warm enough for 9°, and for 19° without the Navy Wool Coat. "
                + "Navy and classic pieces, as you chose in Your style; dressed right for work.",
            "Navy and white with a dark red accent. All classic pieces; dressed right for work.",
        ])
        for text in texts.compactMap(\.self) {
            #expect(!text.contains(":"))
            #expect(text.count { $0 == ";" } <= 1)
        }
    }

    /// Colors the app can't name leave their place to the fourth reason, and pieces keep the names their rows show.
    @Test func aReasonWithoutWordsLeavesItsPlaceToTheNext() {
        let unsayable = OutfitReason.colors(neutrals: [[Self.white, Self.navy]], accents: [])
        let jeans = Self.piece("Levi's 501", .bottom, "#27324A")
        let reasons: [OutfitReason] = [
            unsayable, .warmEnough(coolestC: 9, comingOff: nil), .sharedStyle(.classic), .dressCode(.work),
            .shoesGoWith(jeans),
        ]
        #expect(OutfitExplanation.text(for: reasons, unit: .celsius)
            == "Warm enough for 9°. All classic pieces; dressed right for work.")
        #expect(OutfitExplanation.text(for: [.shoesGoWith(jeans)], unit: .celsius)
            == "Shoes that go with the Levi's 501.")
    }

    /// A reason that can't be said plainly leaves the others as they are.
    @Test func aReasonWithNoPlainWordsIsLeftOut() {
        let unsayable = OutfitReason.colors(neutrals: [[Self.orange]], accents: [[Self.orange]])
        #expect(OutfitExplanation.text(for: [unsayable], unit: .celsius) == nil)
        #expect(OutfitExplanation.text(for: [unsayable, .dressCode(.work), .sharedStyle(.classic)], unit: .celsius)
            == "Dressed right for work. All classic pieces.")
    }

    // MARK: From an outfit

    /// The same outfit on a 9° casual day and with no day at all (saved, worn, from the chat): without one, nothing
    /// is said about the weather, the occasion or taste.
    @Test func anOutfitWithoutADaySaysNothingThatNeedsOne() {
        let outfit = Outfit(items: [Self.coat, Self.shirt, Self.chinos, Self.shoes])
        let profile = StyleProfile(preferences: StylePreferences(lovedColors: [.navy]))
        let day = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 9),
            date: Date(timeIntervalSince1970: 0),
            profile: profile
        )
        #expect(OutfitExplanation.text(for: outfit, context: day, unit: .celsius)
            == "Navy, white, and dark brown go together easily; navy, as you chose in Your style. "
            + "Warm enough for 9°.")
        #expect(OutfitExplanation.text(for: outfit, context: nil, unit: .celsius)
            == "Navy, white, and dark brown go together easily.")
    }

    /// A trip day's card shows the day's range and the plan dressed it for the middle: the same outfit and day say
    /// nothing about the weather there, and everything else as before.
    @Test func aTripDaySaysNothingAboutTheWeather() {
        let outfit = Outfit(items: [Self.coat, Self.shirt, Self.chinos, Self.shoes])
        let day = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 9),
            date: Date(timeIntervalSince1970: 0),
            profile: .wardrobeOnly(.menswear)
        )
        #expect(OutfitExplanation.text(for: outfit, context: day, unit: .celsius)
            == "Navy, white, and dark brown go together easily; all classic pieces. Warm enough for 9°.")
        #expect(OutfitExplanation.text(for: outfit, context: day, sayingWeather: false, unit: .celsius)
            == "Navy, white, and dark brown go together easily. All classic pieces; dressed right for a casual day.")
    }

    /// A trip day's open outfit is rebuilt from the closet as its card is: a tee refiled as a layer since takes its
    /// new place, a deleted piece is gone, and the rest are as edited.
    @Test func aTripDaysOutfitIsRebuiltFromTheClosetAsItIsNow() {
        let outfit = Outfit(items: [Self.coat, Self.shirt, Self.chinos, Self.shoes])
        var refiled = Self.shirt
        refiled.category = .midLayer
        var renamed = Self.chinos
        renamed.name = "Levi's 501"
        let closet = [Self.coat, refiled, renamed].reduce(into: [String: Item]()) { $0[$1.id] = $1 }
        let now = OutfitDetailView.asPlanned(outfit, in: closet)
        #expect(now.top == nil)
        #expect(now.midLayer == refiled)
        #expect(now.bottom?.name == "Levi's 501")
        #expect(now.shoes == nil)
        #expect(now.outerwear == Self.coat)
    }

    // MARK: Found in review

    /// What is said of a top, trousers and shoes in these colors, with no day.
    private func colorsOnly(_ top: String, _ bottom: String, _ shoes: String) -> String? {
        let outfit = Outfit(items: [
            Self.piece("Top", .top, top), Self.piece("Bottom", .bottom, bottom), Self.piece("Shoes", .shoes, shoes),
        ])
        return OutfitExplanation.text(for: outfit, context: nil, unit: .celsius)
    }

    /// The engine sorts colors more coarsely than the pieces' rows name them: a forest green sweater and dark grey
    /// trousers are one color to it, and so are a near-black navy and black. Saying either name for the lot is false.
    @Test func piecesTheEngineCallsOneColorButTheRowsNameTwoGetNoColorSentence() {
        #expect(ItemColor(hex: "#26382B").name == "dark green")
        #expect(colorsOnly("#26382B", "#3A3A3C", "#39393B") == nil)
        #expect(ItemColor(hex: "#191D28").name == "navy")
        #expect(colorsOnly("#191D28", "#141414", "#121212") == nil)
    }

    /// And the other way: light blue and denim blue are two colors to the engine and one name on the rows.
    @Test func twoEngineColorsUnderOneNameGetNoColorSentence() {
        #expect(ItemColor(hex: "#9DB8D9").name == ItemColor(hex: "#4E6C8F").name)
        #expect(colorsOnly("#9DB8D9", "#4E6C8F", "#F2F2F0") == nil)
    }

    /// On a day that swings, the weather score judges what stays on: the hoodie has to be named as coming off.
    @Test func lightEnoughNamesTheLayerItLeavesOut() {
        let outfit = Outfit(items: [
            Self.hoodie, Self.piece("White tee", .top, "#F4F4F2", warmth: 1),
            Self.piece("Navy shorts", .bottom, "#1F2A44", warmth: 1), Self.piece("White sneakers", .shoes, "#F2F2F0"),
        ])
        let day = OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: 18, dayRange: 18 ... 26),
            date: Date(timeIntervalSince1970: 0)
        )
        let text = OutfitExplanation.text(for: outfit, context: day, unit: .celsius) ?? ""
        #expect(text.contains("Light enough for 26° without the Grey Hoodie"), "\(text)")
    }

    /// Whatever Today suggests from the demo closet, on any occasion and from freezing to hot: two sentences at
    /// most, and the warmest of a closet that is too cold for the day is never called warm enough.
    @Test func everyDemoSuggestionIsExplainedInTwoSentencesAtMost() throws {
        let closet = try DemoCloset.items()
        let generator = OutfitGenerator()
        for occasion in Occasion.allCases {
            for feelsLike in stride(from: -5.0, through: 35, by: 10) {
                let weather = Weather(feelsLikeC: feelsLike, dayRange: feelsLike ... feelsLike + 8)
                let context = OutfitContext(occasion: occasion, weather: weather, date: Date(timeIntervalSince1970: 0))
                for scored in generator.suggest(from: closet, context: context) {
                    let text = OutfitExplanation.text(for: scored.outfit, context: context, unit: .celsius) ?? ""
                    let label = "\(occasion) at \(feelsLike)°: \(text)"
                    #expect(text.components(separatedBy: ". ").count <= 2, "\(label)")
                    #expect(!text.contains(":"), "\(label)")
                    #expect(text.count { $0 == ";" } <= 1, "\(label)")
                    #expect(scored.isWarmEnough || !text.contains("Warm enough"), "\(label)")
                }
            }
        }
    }
}
