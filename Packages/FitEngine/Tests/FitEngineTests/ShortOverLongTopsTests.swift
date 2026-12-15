import Foundation
import Testing
@testable import FitEngine

/// A made-up closet for a short-sleeve tee worn over a thin long sleeve. Nadav, 2026-12-15: "a short sleeve worn
/// over a long sleeve is a valid stylish option sometimes".
enum ShortOverLongCloset {
    typealias Worn = LayeredCloset

    static let graphicTee = Worn.piece("Black graphic tee", .top, "#111111", pattern: .graphic)
    static let stripedTee = Worn.piece("Navy striped tee", .top, "#22304D", pattern: .stripe)
    static let printTee = Worn.piece("Red print tee", .top, "#B23A2E", pattern: .print)
    /// A mid-weight long sleeve (warmth 2) and a thin one (warmth 1).
    static let waffleHenley = Worn.piece("Cream waffle henley", .top, "#EFE6D2", warmth: 2)
    static let greyLongTee = Worn.piece("Grey long-sleeve tee", .top, "#9A9A9A", warmth: 2)
    static let thinLongTee = Worn.piece("White long-sleeve tee", .top, "#F5F5F2")

    /// The graphic tee over the mid-weight henley, and over the thin long sleeve, with chinos and sneakers.
    static let pair = Outfit(items: [graphicTee, waffleHenley, Worn.chinos, Worn.sneakers])
    static let thinPair = Outfit(items: [graphicTee, thinLongTee, Worn.chinos, Worn.sneakers])

    static func top(
        _ name: String,
        type: String? = nil,
        hex: String? = "#F5F5F2",
        owner: Sleeve? = nil,
        pattern: ItemPattern = .solid,
        warmth: Int = 1
    ) -> Item {
        Item(
            id: name, name: name, category: .top, subcategory: type, colors: hex.map { [ItemColor(hex: $0)] } ?? [],
            pattern: pattern, formality: 2, warmth: warmth, ownerSleeve: owner
        )
    }
}

/// Which two tops make a short sleeve over a long sleeve, read from their words and tags.
struct ShortOverLongKindTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset

    /// What `name` is when worn over the mid-weight long-sleeve tee.
    private func over(_ name: String, type: String? = nil, owner: Sleeve? = nil, warmth: Int = 1) -> Layering.Kind? {
        Layering.kind(
            outer: Short.top(name, type: type, hex: "#111111", owner: owner, warmth: warmth),
            inner: Short.greyLongTee
        )
    }

    /// What `name` is when worn under the graphic tee.
    private func under(
        _ name: String,
        type: String? = nil,
        owner: Sleeve? = nil,
        pattern: ItemPattern = .solid,
        warmth: Int = 2
    ) -> Layering.Kind? {
        Layering.kind(
            outer: Short.graphicTee,
            inner: Short.top(name, type: type, owner: owner, pattern: pattern, warmth: warmth)
        )
    }

    @Test func aShortSleeveTeeGoesOverAThinLongSleeve() {
        #expect(Layering.kind(outer: Short.graphicTee, inner: Short.greyLongTee) == .shortOverLong)
        #expect(Layering.kind(outer: Short.graphicTee, inner: Short.waffleHenley) == .shortOverLong)
        #expect(Layering.kind(outer: Worn.whiteTee, inner: Short.waffleHenley) == .shortOverLong)
        #expect(Layering.kind(outer: Short.graphicTee, inner: Short.thinLongTee) == .shortOverLong)
        #expect(Layering.isAllowed(outer: Short.graphicTee, inner: Short.waffleHenley))
        #expect(Short.pair.layering == .shortOverLong)
        #expect(Rules.compositionViolations(of: Short.pair).isEmpty)
        // One top over itself is nothing.
        #expect(Layering.kind(outer: Short.graphicTee, inner: Short.graphicTee) == nil)
    }

    /// Which top is over which decides how the two are worn: the same henley and tee make both.
    @Test func theOrderDecidesTheKind() {
        #expect(Layering.kind(outer: Pulled.navyHenley, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Worn.whiteTee, inner: Pulled.navyHenley) == .shortOverLong)
        #expect(Layering.kind(outer: Pulled.blackLongTee, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Worn.whiteTee, inner: Pulled.blackLongTee) == .shortOverLong)
        // The open shirt is what it was, and nothing goes over it.
        #expect(Layering.kind(outer: Worn.blueOxford, inner: Worn.whiteTee) == .openShirt)
        #expect(Layering.kind(outer: Worn.whiteTee, inner: Worn.blueOxford) == nil)
    }

    /// The tee over can be the loud one of the two: the classic is a graphic tee over a plain long sleeve.
    @Test func aGraphicStripedOrStatementTeeGoesOver() {
        #expect(Layering.kind(outer: Short.stripedTee, inner: Short.waffleHenley) == .shortOverLong)
        #expect(Layering.kind(outer: Short.printTee, inner: Short.waffleHenley) == .shortOverLong)
        let loud = Worn.piece("Tie-dye tee", .top, "#B23A2E", pattern: .print, statement: true)
        #expect(Layering.kind(outer: loud, inner: Short.waffleHenley) == .shortOverLong)
        #expect(over("Black t-shirt") == .shortOverLong)
        #expect(over("Black short-sleeve tee") == .shortOverLong)
        #expect(over("Black top", type: "t-shirt") == .shortOverLong)
    }

    /// The top over is a tee by its words, with short sleeves, and no other kind of top.
    @Test(arguments: [
        "Black polo", "Black polo tee", "Black tank top", "Black tank tee", "Black sleeveless tee", "Black top",
        "Black shirt", "Black button-front tee", "Black buttondown tee", "Black running tee", "Black training tee",
        "Black compression tee", "Black long-sleeve tee", "Black short-sleeve henley", "Black henley tee",
        "Black camp shirt", "Black short-sleeve blouse",
    ])
    func otherTopsDoNotGoOverALongSleeve(name: String) {
        #expect(over(name) == nil)
        #expect(!Layering.canBeOuter(Short.top(name), of: .shortOverLong))
    }

    @Test func aSportyOrHeavyTeeOverIsRefused() {
        var sporty = Short.graphicTee
        sporty.styleTags = [.sporty]
        #expect(Layering.kind(outer: sporty, inner: Short.waffleHenley) == nil)
        #expect(over("Black heavy tee", warmth: 2) == nil)
        // A running tee over a base layer is exercise kit, not a look.
        #expect(Layering.kind(outer: Short.top("Black running tee"), inner: Short.top("Grey base layer")) == nil)
    }

    /// The sleeve the owner set wins over the words, both ways and for both tops. Three-quarter sleeves are
    /// neither the short sleeve over nor the long one under, unless he says so.
    @Test func theOwnersSleeveDecides() {
        #expect(over("Black tee", owner: .long) == nil)
        #expect(over("Black tee", owner: .sleeveless) == nil)
        #expect(over("Black long-sleeve tee", owner: .short) == .shortOverLong)
        #expect(over("Black 3/4-sleeve tee") == nil)
        #expect(over("Black three-quarter sleeve tee") == nil)
        #expect(over("Black 3/4-sleeve tee", owner: .short) == .shortOverLong)
        // His sleeve doesn't make a top with no word for what it is a tee.
        #expect(over("Black top", owner: .short) == nil)

        #expect(under("White long-sleeve tee", owner: .short) == nil)
        #expect(under("White tee", owner: .long) == .shortOverLong)
        #expect(under("White 3/4-sleeve tee") == nil)
        #expect(under("White 3/4-sleeve henley") == nil)
        #expect(under("White three-quarter sleeve tee") == nil)
        #expect(under("White 3/4-sleeve tee", owner: .long) == .shortOverLong)
        #expect(under("White henley", owner: .short) == nil)
        #expect(under("White top", owner: .long) == nil)
    }

    /// Under goes a thin long sleeve by its words: a long-sleeve tee, a henley, a waffle or thermal top, or a base
    /// layer. A top whose words don't say its sleeves are long isn't one.
    @Test func aThinLongSleeveGoesUnder() {
        #expect(under("White long-sleeve tee") == .shortOverLong)
        #expect(under("White long sleeved T-shirt") == .shortOverLong)
        #expect(under("White henley") == .shortOverLong)
        #expect(under("White waffle henley") == .shortOverLong)
        #expect(under("White long-sleeve waffle top") == .shortOverLong)
        #expect(under("White long-sleeve thermal top") == .shortOverLong)
        #expect(under("White base layer") == .shortOverLong)
        #expect(under("White long-sleeve tee", warmth: 1) == .shortOverLong)
        #expect(under("White slub long-sleeve tee", pattern: .textured) == .shortOverLong)
        // Unknown sleeves aren't long ones.
        #expect(under("White waffle top") == nil)
        #expect(under("White thermal top") == nil)
        #expect(under("White waffle top", owner: .long) == .shortOverLong)
        // A henley is long-sleeved unless its words say otherwise, however a shop filed it.
        #expect(under("White henley", type: "t-shirt") == .shortOverLong)
        #expect(under("White short-sleeve henley") == nil)
    }

    @Test(arguments: [
        "White tee", "White long-sleeve top", "White sweatshirt", "White long-sleeve sweater", "White henley sweater",
        "White hoodie", "White turtleneck", "White rugby", "White long-sleeve polo", "White long-sleeve polo tee",
        "White oxford shirt", "White long-sleeve button-front tee", "White long-sleeve buttondown tee",
        "White long-sleeve running tee", "White long-sleeve training tee", "White compression base layer",
        "White tank top",
    ])
    func otherTopsDoNotGoUnderATee(name: String) {
        #expect(under(name) == nil)
    }

    /// The sleeves are the only part of it seen, so a second pattern there fights the tee; and it is the quiet one
    /// of the two, as under any top.
    @Test func theLongSleeveUnderIsPlainThinAndQuiet() {
        #expect(under("White striped long-sleeve tee", pattern: .stripe) == nil)
        #expect(under("White graphic long-sleeve tee", pattern: .graphic) == nil)
        #expect(under("White check long-sleeve tee", pattern: .check) == nil)
        #expect(under("White long-sleeve tee", warmth: 3) == nil)
        let loud = Worn.piece("Neon long-sleeve tee", .top, "#D9F03C", warmth: 2, statement: true)
        let dressy = Worn.piece("White merino long-sleeve tee", .top, "#F5F5F2", formality: 4, warmth: 2)
        var sporty = Short.greyLongTee
        sporty.styleTags = [.sporty]
        var sportyBaseLayer = Short.top("White base layer", warmth: 2)
        sportyBaseLayer.styleTags = [.sporty]
        for inner in [loud, dressy, sporty, sportyBaseLayer] {
            #expect(Layering.kind(outer: Short.graphicTee, inner: inner) == nil, "\(inner.name)")
        }
        // More than a step dressier than the tee over it (`ShortOverLongWordTests`): under a smart tee the merino
        // one is fine.
        let smartTee = Worn.piece("Black pima tee", .top, "#111111", formality: 3)
        #expect(Layering.kind(outer: smartTee, inner: dressy) == .shortOverLong)
    }

    /// The sleeves show whatever their color: a black long sleeve under a black tee is a look, and nothing has to
    /// be measured.
    @Test func noContrastIsAsked() {
        let blackLongTee = Short.top("Black long-sleeve tee", hex: "#111111", warmth: 2)
        #expect(Layering.kind(outer: Short.graphicTee, inner: blackLongTee) == .shortOverLong)
        let plainTee = Short.top("Tee", hex: nil)
        let plainLongTee = Short.top("Long-sleeve tee", hex: nil, warmth: 2)
        #expect(Layering.kind(outer: plainTee, inner: plainLongTee) == .shortOverLong)
        #expect(Layering.kind(outer: plainTee, inner: Short.waffleHenley) == .shortOverLong)
        // The pulled-on pair still needs the tee to show.
        #expect(Layering.kind(outer: Pulled.blackLongTee, inner: Short.top("Black tee", hex: "#111111")) == nil)
    }

    /// What the search asks before it looks for a long sleeve to go under: a tee can go over one, and no top can
    /// be the one over in two ways.
    @Test func aTeeThatCanGoOverIsKnownWithoutALongSleeve() {
        #expect(Layering.canBeOuter(Short.graphicTee, of: .shortOverLong))
        #expect(Layering.canBeOuter(Worn.whiteTee, of: .shortOverLong))
        #expect(!Layering.canBeOuter(Short.waffleHenley, of: .shortOverLong))
        #expect(!Layering.canBeOuter(Short.greyLongTee, of: .shortOverLong))
        #expect(!Layering.canBeOuter(Worn.blueOxford, of: .shortOverLong))
        #expect(!Layering.canBeOuter(Worn.greyTank, of: .shortOverLong))
        #expect(!Layering.canBeOuter(Worn.chinos, of: .shortOverLong))
        // A henley a shop filed under "t-shirt" is a henley: pulled on over a tee, never the tee over.
        let filed = Short.top("Navy henley", type: "t-shirt", hex: "#22304D")
        #expect(Layering.canBeOuter(filed, of: .pulledOn))
        #expect(!Layering.canBeOuter(filed, of: .shortOverLong))
        let tops = [
            Short.graphicTee, Short.stripedTee, Worn.whiteTee, Worn.greyTank, Short.waffleHenley, Short.greyLongTee,
            Short.thinLongTee, Pulled.navyHenley, Worn.henley, Worn.blueOxford, Worn.linenShirt, filed,
        ]
        for top in tops {
            #expect(Layering.Kind.allCases.count { Layering.canBeOuter(top, of: $0) } <= 1, "\(top.name)")
        }
        for outer in tops {
            for inner in tops {
                if let kind = Layering.kind(outer: outer, inner: inner) {
                    #expect(Layering.canBeOuter(outer, of: kind), "\(outer.name) over \(inner.name)")
                }
            }
        }
    }
}

/// The weather a short sleeve over a long sleeve is worn in: cool days only, when the long sleeve is needed, and a
/// step cooler than an open shirt, since it can't be opened.
struct ShortOverLongWeatherTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    typealias Short = ShortOverLongCloset

    private func violations(_ outfit: Outfit, _ feelsLike: Double) -> [Violation] {
        Rules.violations(of: outfit, context: Worn.day(.casual, feelsLike))
    }

    private func with(_ outfit: Outfit, _ more: Item...) -> Outfit {
        Outfit(items: outfit.items + more)
    }

    private func suits(_ inner: Item, _ feelsLike: Double, under jacket: Item? = nil) -> Bool {
        Layering.suits(outer: Short.graphicTee, inner: inner, context: Worn.day(.casual, feelsLike), under: jacket)
    }

    /// A tee over a mid-weight long sleeve (warmth 3 together) with no jacket: warm enough from 11°.
    @Test(arguments: [12.0, 16, 17.9])
    func aCoolDayWearsItWithNoJacket(feelsLike: Double) {
        #expect(violations(Short.pair, feelsLike).isEmpty)
        #expect(suits(Short.waffleHenley, feelsLike))
    }

    /// The look is for days whose coolest part is below 18°: from there the tee alone, or the long sleeve alone,
    /// is the outfit.
    @Test(arguments: [18.0, 20, 24])
    func aMildDayDoesNotWearIt(feelsLike: Double) {
        #expect(violations(Short.pair, feelsLike).contains(.unneededLayer))
        #expect(violations(Short.thinPair, feelsLike).contains(.unneededLayer))
        #expect(!suits(Short.waffleHenley, feelsLike))
        #expect(!suits(Short.thinLongTee, feelsLike))
    }

    /// The cut is the day's coolest part, in the rules and in the search alike.
    @Test func theCutIsAt18AtTheCoolestPartOfTheDay() {
        #expect(violations(Short.thinPair, 17.9).isEmpty)
        #expect(violations(Short.thinPair, 18) == [.unneededLayer])
        #expect(suits(Short.thinLongTee, 17.9))
        #expect(!suits(Short.thinLongTee, 18))
        let closet = [Short.graphicTee, Short.thinLongTee, Worn.chinos, Worn.sneakers]
        let found = { (feelsLike: Double) in
            Set(
                OutfitGenerator().allOutfits(from: closet, context: Worn.day(.casual, feelsLike))
                    .map(\.outfit.topsAsWorn)
            )
        }
        #expect(found(17.9).contains("Black graphic tee over White long-sleeve tee"))
        #expect(found(18) == ["Black graphic tee", "White long-sleeve tee"])
        // An afternoon of 24° after a morning of 16°: the morning is what decides.
        let swing = OutfitContext(
            occasion: .casual, weather: Weather(feelsLikeC: 22, dayRange: 16 ... 24), date: Worn.date
        )
        #expect(!Rules.violations(of: Short.thinPair, context: swing).contains(.unneededLayer))
        // Someone who runs warm feels 16° as 19°.
        let warm = OutfitContext(
            occasion: .casual, weather: Weather(feelsLikeC: 16), date: Worn.date,
            profile: StyleProfile(temperatureFeel: .runsWarm)
        )
        #expect(Rules.violations(of: Short.thinPair, context: warm) == [.unneededLayer])
        #expect(!Layering.suits(outer: Short.graphicTee, inner: Short.thinLongTee, context: warm))
    }

    /// The thin pair (warmth 2 together) is a step too cold under 17° with nothing over it.
    @Test func theThinPairNeedsAJacketOnAColderDay() {
        #expect(violations(Short.thinPair, 12) == [.tooCold])
        #expect(violations(with(Short.thinPair, Pulled.lightJacket), 12).isEmpty)
        #expect(violations(Short.pair, 8) == [.tooCold])
        #expect(violations(with(Short.pair, Worn.jacket), 8).isEmpty)
    }

    /// The long sleeve is there for warmth: under a jacket warm enough with the tee alone it is one piece too
    /// many, whether the jacket was asked for or found by the search.
    @Test func aJacketThatMakesTheLongSleeveUnneededIsRefused() {
        // At 15° the day calls for 4: the tee and a light jacket make 3, the tee and the field jacket 4.
        #expect(violations(with(Short.pair, Pulled.lightJacket), 15).isEmpty)
        #expect(violations(with(Short.pair, Worn.jacket), 15) == [.unneededLayer])
        #expect(suits(Short.waffleHenley, 15, under: Pulled.lightJacket))
        #expect(!suits(Short.waffleHenley, 15, under: Worn.jacket))

        let generator = OutfitGenerator()
        let closet = [
            Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers, Worn.jacket, Pulled.lightJacket,
        ]
        let cool = Worn.day(.casual, 15)
        let asked = generator.build(from: closet, context: cool, mustInclude: Worn.jacket, beam: 60, isAskedFor: true)
        #expect(!asked.isEmpty)
        #expect(asked.allSatisfy { $0.outfit.innerTop == nil })
        let askedLight = generator.build(
            from: closet, context: cool, mustInclude: Pulled.lightJacket, beam: 60, isAskedFor: true
        )
        #expect(askedLight.contains { $0.outfit.layering == .shortOverLong })
        let searched = generator.build(from: closet, context: cool, mustInclude: nil, beam: 60)
        let layered = searched.filter { $0.outfit.layering == .shortOverLong }
        #expect(layered.contains { $0.outfit.outerwear == Pulled.lightJacket })
        #expect(layered.contains { $0.outfit.outerwear == nil })
        #expect(!layered.contains { $0.outfit.outerwear == Worn.jacket })
    }

    /// The two tops stay on through the afternoon and can't be opened: a step under what the warmest part takes.
    @Test func onADayThatSwingsItStaysAStepCooler() {
        let day = { (range: ClosedRange<Double>) in
            OutfitContext(
                occasion: .casual, weather: Weather(feelsLikeC: range.lowerBound + 2, dayRange: range), date: Worn.date
            )
        }
        // 13° to 20°: the pair is right for both ends.
        #expect(Rules.isValid(Short.pair, context: day(13 ... 20)))
        // 13° to 23°: three together is what 23° takes at most, and the pair must stay a step under it. The thin
        // pair is cool enough, and needs a jacket for the morning.
        #expect(Rules.violations(of: Short.pair, context: day(13 ... 23)) == [.tooWarm])
        #expect(!Layering.suits(outer: Short.graphicTee, inner: Short.waffleHenley, context: day(13 ... 23)))
        #expect(Rules.violations(of: Short.thinPair, context: day(13 ... 23)) == [.tooCold])
        #expect(Rules.isValid(with(Short.thinPair, Pulled.lightJacket), context: day(13 ... 23)))
        #expect(Layering.suits(outer: Short.graphicTee, inner: Short.thinLongTee, context: day(13 ... 26)))
        // 15° to 27°: nothing over a long sleeve stays on through such an afternoon.
        #expect(Rules.violations(of: with(Short.thinPair, Pulled.lightJacket), context: day(15 ... 27)) == [.tooWarm])
        // An open shirt as warm keeps its own rule.
        #expect(Layering.suits(outer: Worn.blueOxford, inner: Worn.whiteTee, context: day(13 ... 23)))
    }

    @Test func aMidLayerOverThePairIsRefused() {
        let piled = with(Short.pair, Worn.cardigan)
        #expect(!Rules.compositionViolations(of: piled).isEmpty)
        #expect(!Rules.isValid(piled, context: Worn.day(.casual, 8), builtAround: Worn.cardigan))
    }
}
