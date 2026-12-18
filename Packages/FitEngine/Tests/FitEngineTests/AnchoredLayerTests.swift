import Foundation
import Testing
@testable import FitEngine

/// "Outfits with this" for a mid layer. Nadav opened it for his olive half-zip at 8° and read that nothing in his
/// closet was warm enough, with coats hanging in it: the half-zip was refused the jacket the morning needed.
struct AnchoredLayerTests {
    private static let halfZip = piece("halfzip", .midLayer, "#5B6B3A", warmth: 3, [.sporty, .outdoor], .technical)
    private static let lightJacket = piece("jacket", .outerwear, "#2B2B2B", warmth: 2, [.minimal], .cotton)
    private static let parka = piece("parka", .outerwear, "#1F2A44", warmth: 5, [.outdoor], .technical)
    private static let sneakers = piece("sneakers", .shoes, "#F2F0EA", warmth: 2, [.minimal])
    private static let boots = piece("boots", .shoes, "#5A3A22", warmth: 4, [.outdoor], .leather)
    private static let whiteTee = piece("tee-white", .top, "#F2F0EA", warmth: 1, [.minimal], .cotton)
    private static let jeans = piece("jeans", .bottom, "#2B3A55", warmth: 3, [.classic], .denim)
    private static let closet = [
        halfZip, lightJacket, parka, sneakers, boots, whiteTee, jeans,
        piece("tee-grey", .top, "#7E7C78", warmth: 1, [.minimal], .cotton),
        piece("chinos", .bottom, "#C8B89A", warmth: 2, [.classic], .cotton, formality: 3),
    ]

    private static func piece(
        _ id: String,
        _ category: ItemCategory,
        _ hex: String,
        warmth: Int,
        _ styles: Set<StyleTag>,
        _ fabric: Fabric? = nil,
        formality: Int = 2
    ) -> Item {
        Item(
            id: id,
            name: id,
            category: category,
            colors: [ItemColor(hex: hex, proportion: 1)],
            formality: formality,
            warmth: warmth,
            styleTags: styles,
            fabric: fabric
        )
    }

    private func day(
        _ feelsLike: Double,
        _ range: ClosedRange<Double>? = nil,
        feel: TemperatureFeel = .average
    ) -> OutfitContext {
        OutfitContext(
            occasion: .casual,
            weather: Weather(feelsLikeC: feelsLike, dayRange: range),
            date: Fixtures.startDate,
            profile: StyleProfile(temperatureFeel: feel)
        )
    }

    private func outfit(_ layers: Item...) -> Outfit {
        Outfit(items: layers + [Self.whiteTee, Self.jeans, Self.sneakers])
    }

    /// 8° now, on days that stay cool and on ones that warm up to the high teens, for someone who runs warm (dressed
    /// 3° warmer) and for most people.
    @Test(arguments: [TemperatureFeel.runsWarm, .average], [nil, 6 ... 14, 8 ... 16, 5 ... 19, 6 ... 17, 8 ... 21])
    func aMidLayerGetsAnOutfitThatIsWarmEnough(feel: TemperatureFeel, range: ClosedRange<Double>?) throws {
        let found = OutfitGenerator().suggest(
            from: Self.closet,
            context: day(8, range, feel: feel),
            mustInclude: Self.halfZip
        )
        let first = try #require(found.first)
        #expect(first.isWarmEnough, "\(first.id)")
        for suggestion in found {
            #expect(suggestion.outfit.contains(Self.halfZip), "\(suggestion.id)")
            #expect(suggestion.isWarmEnough, "\(suggestion.id)")
        }
    }

    /// The cause Nadav hit: a morning of 8° that warms past 20° allows one layer, and a tee under the half-zip is
    /// too cold for the morning. The half-zip he asked for needs the jacket over it.
    @Test func aJacketGoesOverTheLayerAskedForWhenTheMorningNeedsIt() {
        let coldMorningMildAfternoon = day(8, 5 ... 19, feel: .runsWarm)
        let stack = outfit(Self.halfZip, Self.lightJacket)

        #expect(Rules.violations(of: outfit(Self.halfZip), context: coldMorningMildAfternoon) == [.tooCold])
        #expect(Rules.violations(of: stack, context: coldMorningMildAfternoon) == [.tooManyLayers])
        #expect(Rules.violations(of: stack, context: coldMorningMildAfternoon, builtAround: Self.halfZip).isEmpty)
    }

    /// With only a heavy coat to go over it, the half-zip isn't what keeps the outfit warm, and was dropped as a
    /// layer the day doesn't call for: the same false note. Since 2026-12-18 it has its place asked for or not: the
    /// parka needs it, since the tee alone is too light for it (`Rules.hasUnneededLayer`).
    @Test func theLayerAskedForIsWornUnderAHeavyCoat() throws {
        let onlyTheParka = Self.closet.filter { $0 != Self.lightJacket }
        let found = OutfitGenerator().suggest(from: onlyTheParka, context: day(8), mustInclude: Self.halfZip)
        let first = try #require(found.first)
        #expect(first.isWarmEnough)
        #expect(first.outfit.outerwear == Self.parka)
        #expect(Rules.violations(of: outfit(Self.halfZip, Self.parka), context: day(8)).isEmpty)
        #expect(Rules.isTooLightUnderCoat(outfit(Self.parka)))
    }

    /// Asking for a layer changes nothing for a jacket the day doesn't need: at 13° the half-zip is enough.
    @Test func aJacketTheDayDoesNotNeedStillStaysHome() {
        let stack = outfit(Self.halfZip, Self.lightJacket)
        #expect(Rules.violations(of: stack, context: day(13), builtAround: Self.halfZip) == [.unneededLayer])
        let mild = day(20, 15 ... 23)
        #expect(Rules.violations(of: stack, context: mild, builtAround: Self.halfZip).contains(.tooManyLayers))
        for suggestion in OutfitGenerator().suggest(from: Self.closet, context: day(13), mustInclude: Self.halfZip) {
            #expect(suggestion.outfit.outerwear == nil, "\(suggestion.id)")
        }
    }

    /// Only a mid layer asked for is spared. Built around a light jacket at 13°, a tee under it is enough; the
    /// half-zip alone is enough too, so the jacket over it is still the layer the day doesn't need.
    @Test func aJacketAskedForBringsNoLayerTheDayDoesNotNeed() {
        let layered = outfit(Self.halfZip, Self.lightJacket)
        #expect(Rules.violations(of: layered, context: day(13), builtAround: Self.lightJacket) == [.unneededLayer])

        let found = OutfitGenerator().suggest(from: Self.closet, context: day(13), mustInclude: Self.lightJacket)
        #expect(!found.isEmpty)
        for suggestion in found {
            #expect(suggestion.isWarmEnough, "\(suggestion.id)")
            #expect(suggestion.outfit.midLayer == nil, "\(suggestion.id)")
        }
    }

    /// The morning Nadav hit, with only a heavy coat to go over the half-zip: the coat is allowed over it, and the
    /// half-zip isn't dropped as the layer the coat makes unnecessary.
    @Test func onADayThatWarmsUpTheLayerAskedForIsWornUnderAHeavyCoat() throws {
        let coldMorningMildAfternoon = day(8, 5 ... 19, feel: .runsWarm)
        let underTheParka = outfit(Self.halfZip, Self.parka)
        #expect(Rules.violations(of: underTheParka, context: coldMorningMildAfternoon, builtAround: Self.halfZip)
            .isEmpty)
        #expect(Rules.violations(of: underTheParka, context: coldMorningMildAfternoon).contains(.tooManyLayers))

        let onlyTheParka = Self.closet.filter { $0 != Self.lightJacket }
        let found = OutfitGenerator()
            .suggest(from: onlyTheParka, context: coldMorningMildAfternoon, mustInclude: Self.halfZip)
        let first = try #require(found.first)
        #expect(first.isWarmEnough)
        #expect(first.outfit.outerwear == Self.parka)
    }

    /// Swapping the half-zip out ends what it was allowed: another layer under the jacket on a one-layer day is
    /// refused, and so is the jacket alone, which is too cold for the morning.
    @Test func swappingOutTheLayerAskedForDropsItsJacket() {
        let context = day(8, 5 ... 19, feel: .runsWarm)
        let hoodie = Self.piece("hoodie", .midLayer, "#8A9A80", warmth: 3, [.street], .cotton)
        let stack = outfit(Self.halfZip, Self.lightJacket)

        let others = OutfitGenerator().swaps(
            replacing: Self.halfZip, in: stack, from: Self.closet + [hoodie], context: context,
            builtAround: Self.halfZip
        )
        #expect(others.isEmpty)
        let withHoodie = outfit(hoodie, Self.lightJacket)
        #expect(Rules.violations(of: withHoodie, context: context, builtAround: Self.halfZip) == [.tooManyLayers])
    }

    /// Days without a piece asked for dress as before: one layer when the afternoon is mild.
    @Test func withNothingAskedForAMildAfternoonStillGetsOneLayer() {
        let found = OutfitGenerator().suggest(from: Self.closet, context: day(8, 5 ... 19, feel: .runsWarm))
        #expect(!found.isEmpty)
        for suggestion in found {
            #expect(suggestion.outfit.midLayer == nil || suggestion.outfit.outerwear == nil, "\(suggestion.id)")
        }
    }

    /// Packing and the gap finder try pieces out with the same search. Nobody asked for those, so the usual rules
    /// hold and what they find is what a plan made from the bag finds again.
    @Test func aPieceOnlyTriedOutIsJudgedAsUsual() {
        let context = day(8, 5 ... 19, feel: .runsWarm)
        let generator = OutfitGenerator()
        #expect(generator.build(from: Self.closet, context: context, mustInclude: Self.halfZip, beam: nil).isEmpty)
        #expect(generator.allOutfits(from: Self.closet, context: context, mustInclude: Self.halfZip).isEmpty)
    }

    /// A swap in an outfit built around the half-zip keeps the jacket it was allowed.
    @Test func swappingAPieceKeepsTheJacketOverTheLayerAskedFor() {
        let context = day(8, 5 ... 19, feel: .runsWarm)
        let stack = outfit(Self.halfZip, Self.lightJacket)
        let generator = OutfitGenerator()

        let shoes = generator.swaps(
            replacing: Self.sneakers, in: stack, from: Self.closet, context: context, builtAround: Self.halfZip
        )
        #expect(shoes.map(\.outfit.shoes?.id) == [Self.boots.id])
        #expect(shoes.allSatisfy { $0.outfit.outerwear == Self.lightJacket && $0.outfit.midLayer == Self.halfZip })
    }

    /// When the piece asked for is what leaves the outfits too cold, they say so: the closet has warmer.
    @Test func outfitsTooColdOnlyWithThePieceAskedForSayItIsThePiece() throws {
        let freezing = day(2)
        let generator = OutfitGenerator()

        let around = try #require(
            generator.suggest(from: Self.closet, context: freezing, mustInclude: Self.lightJacket).first
        )
        #expect(around.coldCause == .pieceAskedFor)
        #expect(!around.isWarmEnough)

        let noParka = Self.closet.filter { $0 != Self.parka }
        let coatless = try #require(generator.suggest(from: noParka, context: freezing, mustInclude: Self.lightJacket)
            .first)
        #expect(coatless.coldCause == .closet)
        #expect(generator.suggest(from: noParka, context: freezing).first?.coldCause == .closet)
        #expect(generator.suggest(from: Self.closet, context: freezing).first?.coldCause == nil)
    }

    /// Adding or taking off an extra leaves the outfit too cold for the reason it was: the note above the
    /// suggestions must not turn into "nothing in your closet is warm enough".
    @Test func anExtrasEditKeepsWhyTheOutfitIsTooCold() throws {
        let freezing = day(2)
        let tote = Self.piece("tote", .bag, "#2B2B2B", warmth: 1, [.minimal])
        let closet = Self.closet + [tote]
        let generator = OutfitGenerator()
        let around = try #require(generator.suggest(from: closet, context: freezing, mustInclude: Self.lightJacket)
            .first)
        #expect(around.coldCause == .pieceAskedFor)
        let bare = Outfit(items: around.outfit.items)

        let withBag = generator.additions(
            of: .bag,
            to: bare,
            from: closet,
            context: freezing,
            coldCause: around.coldCause
        )
        #expect(withBag.first?.outfit.extras == [tote])
        #expect(withBag.first?.coldCause == .pieceAskedFor)
        let withoutBag = generator.swaps(
            replacing: tote, in: Outfit(items: bare.items + [tote]), from: closet, context: freezing,
            coldCause: around.coldCause
        )
        #expect(withoutBag.last?.outfit.extras.isEmpty == true)
        #expect(withoutBag.last?.coldCause == .pieceAskedFor)
        // With no reason known it is the closet's lack, as before; a warm outfit has none whatever is passed.
        #expect(generator.additions(of: .bag, to: bare, from: closet, context: freezing).first?.coldCause == .closet)
        let warm = Outfit(items: [Self.halfZip, Self.parka, Self.whiteTee, Self.jeans, Self.boots])
        let warmWithBag = generator.additions(
            of: .bag,
            to: warm,
            from: closet,
            context: freezing,
            coldCause: .pieceAskedFor
        )
        #expect(warmWithBag.first.map(\.isWarmEnough) == true)
    }

    /// Whether the closet dresses the day without the piece is decided the way Today searches: with stated taste
    /// guiding the search first. Here the search keeps one partial outfit; taste keeps the navy long sleeve, which is
    /// warm enough under the field jacket, where the plain search keeps the white tee, which isn't.
    @Test func theClosetIsJudgedTheWayTodaySearchesIt() throws {
        let longSleeve = Self.piece("long-sleeve", .top, "#1F2A44", warmth: 2, [.minimal], .cotton, formality: 3)
        let fieldJacket = Self.piece("field-jacket", .outerwear, "#6B5B3A", warmth: 3, [.minimal], .cotton)
        let closet = [Self.whiteTee, longSleeve, Self.jeans, Self.sneakers, Self.lightJacket, fieldJacket]
        var cool = day(8)
        cool.profile = StyleProfile(preferences: StylePreferences(lovedColors: [.navy], avoidedColors: [.white]))
        let narrow = OutfitGenerator(beamWidth: 1)

        let guided = narrow.build(from: closet, context: cool, mustInclude: nil, beam: 1, tasteGuidesSearch: true)
        #expect(guided.first?.outfit.top == longSleeve)
        #expect(narrow.build(from: closet, context: cool, mustInclude: nil, beam: 1).isEmpty)

        let around = try #require(narrow.suggest(from: closet, context: cool, mustInclude: Self.lightJacket).first)
        #expect(around.coldCause == .pieceAskedFor)
    }
}
