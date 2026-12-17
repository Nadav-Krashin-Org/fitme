import Foundation
import Testing
@testable import FitEngine

/// A made-up closet for a tee under a pulled-on long sleeve. Nadav, 2026-12-15: "a tee under a pulled-on long sleeve
/// also works". The henley here is a mid-weight one (warmth 2); `LayeredCloset.henley` is a thin one (warmth 1).
enum PulledOnCloset {
    typealias Worn = LayeredCloset

    static let navyHenley = Worn.piece("Navy henley", .top, "#22304D", warmth: 2)
    static let blackLongTee = Worn.piece("Black long-sleeve tee", .top, "#111111", warmth: 2)
    static let creamTee = Worn.piece("Cream tee", .top, "#EFE6D2")
    static let windbreaker = Worn.piece("Grey windbreaker", .outerwear, "#8A8D91")
    static let lightJacket = Worn.piece("Tan light jacket", .outerwear, "#C19A6B", warmth: 2)
    static let shell: Item = {
        var shell = Worn.piece("Black rain shell", .outerwear, "#111111")
        shell.waterResistant = true
        return shell
    }()

    static let warmShell: Item = {
        var shell = Worn.piece("Navy rain jacket", .outerwear, "#22304D", warmth: 2)
        shell.waterResistant = true
        return shell
    }()

    /// The tee under the mid-weight henley, and under the thin one, with chinos and sneakers.
    static let pair = Outfit(items: [navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers])
    static let thinPair = Outfit(items: [Worn.henley, Worn.whiteTee, Worn.chinos, Worn.sneakers])

    static func top(
        _ name: String,
        type: String? = nil,
        hex: String,
        owner: Sleeve? = nil,
        pattern: ItemPattern = .solid
    ) -> Item {
        Item(
            id: name, name: name, category: .top, subcategory: type, colors: [ItemColor(hex: hex)], pattern: pattern,
            formality: 2, warmth: 1, ownerSleeve: owner
        )
    }
}

/// Which two tops make a tee under a pulled-on long sleeve, read from their words, tags and colors.
struct PulledOnKindTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset

    private func over(_ name: String, type: String? = nil, owner: Sleeve? = nil) -> Layering.Kind? {
        Layering.kind(outer: Pulled.top(name, type: type, hex: "#22304D", owner: owner), inner: Worn.whiteTee)
    }

    private func under(
        _ name: String,
        type: String? = nil,
        owner: Sleeve? = nil,
        pattern: ItemPattern = .solid
    ) -> Layering.Kind? {
        Layering.kind(
            outer: Pulled.navyHenley,
            inner: Pulled.top(name, type: type, hex: "#F5F5F2", owner: owner, pattern: pattern)
        )
    }

    @Test func aHenleyOrALongSleeveTeeGoesOverATee() {
        #expect(Layering.kind(outer: Pulled.navyHenley, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Pulled.blackLongTee, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Worn.henley, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.isAllowed(outer: Pulled.navyHenley, inner: Worn.whiteTee))
        #expect(over("Navy long sleeved T-shirt") == .pulledOn)
        // The other way round the two are a short sleeve over a long one (`ShortOverLongKindTests`); until that was
        // an outfit this read nil. One top over itself is nothing.
        #expect(Layering.kind(outer: Worn.whiteTee, inner: Pulled.navyHenley) == .shortOverLong)
        #expect(Layering.kind(outer: Pulled.navyHenley, inner: Pulled.navyHenley) == nil)
        // The open shirt is what it was.
        #expect(Layering.kind(outer: Worn.blueOxford, inner: Worn.whiteTee) == .openShirt)
        #expect(Layering.kind(outer: Worn.linenShirt, inner: Worn.greyTank) == .openShirt)
    }

    /// The top over needs words that say what it is: a henley, or a tee whose sleeve is long.
    @Test(arguments: [
        "Navy tee", "Navy long-sleeve top", "Navy shirt", "Navy long-sleeve running shirt",
        "Navy long-sleeve training tee", "Navy long-sleeve base layer tee", "Navy long-sleeve compression tee",
        "Navy sweatshirt",
        "Navy henley sweater", "Navy hoodie", "Navy turtleneck", "Navy rugby", "Navy long-sleeve polo tee",
        "Navy short-sleeve henley", "Navy sleeveless henley",
    ])
    func otherTopsAreNotPulledOnOverATee(name: String) {
        #expect(over(name) == nil)
    }

    /// A tee named with buttons down its front is neither kind: its words don't say whether it is worn open.
    @Test(arguments: ["Navy long-sleeve button-front tee", "Navy long-sleeve buttondown tee"])
    func aButtonFrontTeeIsNeitherKind(name: String) {
        #expect(over(name) == nil)
        #expect(!Pulled.top(name, hex: "#22304D").opensAtFront)
    }

    /// Three-quarter sleeves aren't long ones, unless the owner says they are. A tee with them isn't the short
    /// sleeve that goes under, either.
    @Test(arguments: ["Navy 3/4-sleeve henley", "Navy 3/4 sleeve henley", "Navy three-quarter-sleeve henley"])
    func threeQuarterSleevesAreNotLong(name: String) {
        #expect(over(name) == nil)
        #expect(over(name, owner: .long) == .pulledOn)
        #expect(under("White 3/4-sleeve tee") == nil)
        #expect(under("White three-quarter sleeve tee") == nil)
        #expect(under("White 3/4-sleeve tee", owner: .short) == .pulledOn)
    }

    /// What the search asks before it looks for a tee to go under: whether a top can be the one over at all.
    @Test func aTopThatCanGoOverIsKnownWithoutATee() {
        #expect(Layering.canBeOuter(Pulled.navyHenley, of: .pulledOn))
        #expect(Layering.canBeOuter(Pulled.blackLongTee, of: .pulledOn))
        #expect(!Layering.canBeOuter(Pulled.navyHenley, of: .openShirt))
        #expect(Layering.canBeOuter(Worn.blueOxford, of: .openShirt))
        #expect(!Layering.canBeOuter(Worn.blueOxford, of: .pulledOn))
        for kind in Layering.Kind.allCases {
            // A tee goes over nothing but a long sleeve (it went over nothing before that was an outfit).
            #expect(Layering.canBeOuter(Worn.whiteTee, of: kind) == (kind == .shortOverLong))
            #expect(!Layering.canBeOuter(Worn.chinos, of: kind))
            #expect(!Layering.canBeOuter(Worn.piece("Heavy flannel shirt", .top, "#8C3B2E", warmth: 3), of: kind))
            #expect(!Layering.canBeOuter(Worn.piece("Navy waffle henley", .top, "#22304D", warmth: 3), of: kind))
        }
        // Every pair that layers has an outer that can be one.
        let tops = [Pulled.navyHenley, Pulled.blackLongTee, Worn.blueOxford, Worn.whiteTee, Worn.greyTank, Worn.henley]
        for outer in tops {
            for inner in tops {
                if let kind = Layering.kind(outer: outer, inner: inner) {
                    #expect(Layering.canBeOuter(outer, of: kind), "\(outer.name) over \(inner.name)")
                }
            }
        }
    }

    /// The sleeve the owner set wins over the words, both ways.
    @Test func theOwnersSleeveDecides() {
        #expect(over("Navy tee", owner: .long) == .pulledOn)
        #expect(over("Navy long-sleeve tee", owner: .short) == nil)
        #expect(over("Navy henley", owner: .short) == nil)
        #expect(over("Navy henley", owner: .sleeveless) == nil)
        #expect(over("Navy short-sleeve henley", owner: .long) == .pulledOn)
        // His sleeve doesn't make a top with no word for what it is a henley.
        #expect(over("Navy top", owner: .long) == nil)
    }

    /// A henley filed under the type "t-shirt" is still a henley: it goes over a tee, and never under one. Its
    /// sleeve reads long, as it is worn (it read short by its type until 2026-12-17, when the rule against a short
    /// sleeve over a short one needed one reading of a sleeve with how two tops layer).
    @Test func aHenleyTypedATShirtIsStillAHenley() {
        #expect(Pulled.top("Navy henley", type: "t-shirt", hex: "#22304D").sleeve == .long)
        #expect(over("Navy henley", type: "t-shirt") == .pulledOn)
        #expect(under("White henley", type: "t-shirt") == nil)
        #expect(under("White short-sleeve henley", type: "t-shirt") == nil)
    }

    @Test func aSportyOrHeavyTopOverIsRefused() {
        var sporty = Pulled.navyHenley
        sporty.styleTags = [.sporty]
        #expect(Layering.kind(outer: sporty, inner: Worn.whiteTee) == nil)
        let heavy = Worn.piece("Navy waffle henley", .top, "#22304D", warmth: 3)
        #expect(Layering.kind(outer: heavy, inner: Worn.whiteTee) == nil)
        // A statement top over a plain tee is fine.
        let loud = Worn.piece("Tie-dye long-sleeve tee", .top, "#22304D", pattern: .print, statement: true)
        #expect(Layering.kind(outer: loud, inner: Worn.whiteTee) == .pulledOn)
    }

    /// Under goes a short-sleeve tee and nothing else: a tank under a henley is an undershirt, not a look.
    @Test func onlyAPlainShortSleeveTeeGoesUnder() {
        #expect(under("White tee") == .pulledOn)
        #expect(under("White t-shirt") == .pulledOn)
        #expect(under("White slub tee", pattern: .textured) == .pulledOn)
        #expect(under("Ivory tank top") == nil)
        #expect(under("White tank tee") == nil)
        #expect(under("White long-sleeve tee") == nil)
        #expect(under("White tee", owner: .long) == nil)
        #expect(under("White tee", owner: .sleeveless) == nil)
        #expect(under("White polo") == nil)
        #expect(under("White short-sleeve blouse") == nil)
        #expect(under("White training tee") == nil)
        // A graphic or a stripe under a henley shows only as an odd edge.
        #expect(under("White graphic tee", pattern: .graphic) == nil)
        #expect(under("White striped tee", pattern: .stripe) == nil)
    }

    /// A tank the owner marked short-sleeved is still a tank by its words. Under an open shirt a tank is fine.
    @Test func aTankWithASleeveSetByHandIsStillATank() {
        let tank = Pulled.top("Ivory tank top", hex: "#F5F5F2", owner: .short)
        #expect(Layering.kind(outer: Pulled.navyHenley, inner: tank) == nil)
        #expect(Layering.kind(outer: Worn.blueOxford, inner: tank) == .openShirt)
    }

    @Test func theTeeUnderIsTheQuietOne() {
        let loud = Worn.piece("Neon tee", .top, "#D9F03C", statement: true)
        let warm = Worn.piece("Heavy white tee", .top, "#F5F5F2", warmth: 2)
        let dressy = Worn.piece("White silk tee", .top, "#F5F5F2", formality: 3)
        var sporty = Worn.whiteTee
        sporty.styleTags = [.sporty]
        for inner in [loud, warm, dressy, sporty] {
            #expect(Layering.kind(outer: Pulled.navyHenley, inner: inner) == nil, "\(inner.name)")
        }
        // No dressier than the top over it: under a smart henley the silk tee is fine.
        let smartHenley = Worn.piece("Navy merino henley", .top, "#22304D", formality: 3, warmth: 2)
        #expect(Layering.kind(outer: smartHenley, inner: dressy) == .pulledOn)
    }

    /// The tee has to show against the top over it: their main colors differ in lightness (OKLab L) by at least
    /// `Layering.leastContrast`, whichever is the lighter.
    @Test(arguments: [
        ("#F5F5F2", "#22304D", true), // white under navy
        ("#EFE6D2", "#111111", true), // cream under black
        ("#111111", "#EFE6D2", true), // black under cream
        ("#9A9A9A", "#22304D", true), // grey under navy
        ("#111111", "#3A3A3C", false), // black under charcoal
        ("#22304D", "#111111", false), // navy under black
        ("#22304D", "#5B6140", false), // navy under olive
        ("#F5F5F2", "#EFE6D2", false), // white under cream
        ("#505050", "#111111", true), // 0.254 apart: just enough
        ("#4D4D4D", "#111111", false), // 0.243 apart: just short
    ])
    func theTeeMustShowAgainstTheTopOverIt(tee: String, henley: String, shows: Bool) {
        let outer = Pulled.top("Henley", hex: henley)
        let inner = Pulled.top("Tee", hex: tee)
        #expect((Layering.kind(outer: outer, inner: inner) == .pulledOn) == shows)
    }

    @Test func withNoColorMeasuredNothingSaysTheTeeShows() {
        let plainHenley = Item(id: "h", name: "Henley", category: .top, colors: [], formality: 2, warmth: 2)
        let plainTee = Item(id: "t", name: "Tee", category: .top, colors: [], formality: 2, warmth: 1)
        #expect(Layering.kind(outer: plainHenley, inner: Worn.whiteTee) == nil)
        #expect(Layering.kind(outer: Pulled.navyHenley, inner: plainTee) == nil)
        #expect(Layering.kind(outer: plainHenley, inner: plainTee) == nil)
        // An open shirt asks nothing of the colors, as before.
        let plainOxford = Item(id: "o", name: "Oxford shirt", category: .top, colors: [], formality: 3, warmth: 2)
        #expect(Layering.kind(outer: plainOxford, inner: plainTee) == .openShirt)
    }

    @Test func itIsAnOutfitInTheOrderWorn() {
        #expect(Rules.compositionViolations(of: Pulled.pair).isEmpty)
        // The other way round the same two tops are another outfit, a short sleeve over a long one. Before that
        // was an outfit the reversed pair was none; a tee over a shirt that opens still isn't.
        let reversed = Outfit(items: [Worn.whiteTee, Pulled.navyHenley, Worn.chinos, Worn.sneakers])
        #expect(Rules.compositionViolations(of: reversed).isEmpty)
        #expect(reversed.id != Pulled.pair.id)
        #expect(Pulled.pair.layering == .pulledOn)
        #expect(Worn.pair.layering == .openShirt)
        #expect(reversed.layering == .shortOverLong)
        let teeOverShirt = Outfit(items: [Worn.whiteTee, Worn.blueOxford, Worn.chinos, Worn.sneakers])
        #expect(!Rules.compositionViolations(of: teeOverShirt).isEmpty)
        #expect(teeOverShirt.layering == nil)
        #expect(Outfit(items: [Worn.whiteTee, Worn.chinos, Worn.sneakers]).layering == nil)
    }
}

/// The weather a tee under a pulled-on long sleeve is worn in: only when the tee is needed for warmth, and a step
/// cooler than an open shirt, which can be opened or taken off.
struct PulledOnWeatherTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset

    private func violations(_ outfit: Outfit, _ feelsLike: Double) -> [Violation] {
        Rules.violations(of: outfit, context: Worn.day(.casual, feelsLike))
    }

    private func with(_ outfit: Outfit, _ more: Item...) -> Outfit {
        Outfit(items: outfit.items + more)
    }

    /// A thin henley over a tee (warmth 2 together): the tee is needed below 22°, where a top of warmth 1 falls
    /// short of the day's 2.
    @Test func aThinHenleyOverATeeIsForDaysUnder22() {
        #expect(violations(Pulled.thinPair, 17).isEmpty)
        #expect(violations(Pulled.thinPair, 21.9).isEmpty)
        #expect(violations(Pulled.thinPair, 22) == [.unneededLayer])
        #expect(violations(Pulled.thinPair, 26.9) == [.unneededLayer])
        #expect(violations(Pulled.thinPair, 27) == [.tooWarm, .unneededLayer])
        // The thin henley alone is an outfit on each of them.
        let alone = Outfit(items: [Worn.henley, Worn.chinos, Worn.sneakers])
        for feelsLike in [21.9, 22, 26.9, 27] {
            #expect(violations(alone, feelsLike).isEmpty, "\(feelsLike)°")
        }
    }

    /// A mid-weight henley over a tee (warmth 3 together): at 17° and up the henley alone is enough, and from 22°
    /// the two are a step too warm as well.
    @Test func aMidWeightHenleyOverATeeIsForDaysUnder17() {
        #expect(violations(Pulled.pair, 11).isEmpty)
        #expect(violations(Pulled.pair, 16.9).isEmpty)
        #expect(violations(Pulled.pair, 17) == [.unneededLayer])
        #expect(violations(Pulled.pair, 21.9) == [.unneededLayer])
        #expect(violations(Pulled.pair, 22) == [.tooWarm, .unneededLayer])
        #expect(violations(Pulled.pair, 27) == [.tooWarm, .unneededLayer])
    }

    /// The open shirt keeps its own rule: a look, never judged as a layer the day doesn't need, with no step taken
    /// off the heat.
    @Test func theOpenShirtIsJudgedAsBefore() {
        for feelsLike in [17, 21.9, 22, 24, 26.9] {
            #expect(violations(Worn.pair, feelsLike).isEmpty, "\(feelsLike)°")
        }
        #expect(violations(Worn.pair, 27) == [.tooWarm])
    }

    /// At 15° the day calls for a warmth of 4 and allows a step less: the mid-weight henley over a tee makes 3.
    @Test func at15TheHenleyAndTeeAreWarmEnoughTogether() {
        #expect(violations(Pulled.pair, 15).isEmpty)
        #expect(violations(Outfit(items: [Pulled.navyHenley, Worn.chinos, Worn.sneakers]), 15) == [.tooCold])
        #expect(violations(Pulled.thinPair, 15) == [.tooCold])
    }

    @Test func at8AJacketGoesOverThePair() {
        #expect(violations(Pulled.pair, 8) == [.tooCold])
        #expect(violations(with(Pulled.pair, Worn.jacket), 8).isEmpty)
        // And over the thin pair, where the tee is still what makes it warm enough.
        #expect(violations(with(Pulled.thinPair, Worn.jacket), 8).isEmpty)
    }

    /// A jacket over the pair is judged as any jacket is, and the tee as needed or not with the jacket on.
    @Test func aJacketTheDayDoesNotNeedIsRefusedOverThePair() {
        #expect(violations(with(Pulled.pair, Worn.jacket), 18) == [.unneededLayer])
        #expect(violations(with(Pulled.thinPair, Pulled.windbreaker), 18) == [.unneededLayer])
        // At 15° a light jacket leaves the tee its job; a warmer one makes the tee one piece too many.
        #expect(violations(with(Pulled.pair, Pulled.windbreaker), 15).isEmpty)
        #expect(violations(with(Pulled.pair, Pulled.lightJacket), 15) == [.unneededLayer])
        #expect(violations(with(Outfit(items: [Pulled.navyHenley, Worn.chinos, Worn.sneakers]), Pulled.lightJacket), 15)
            .isEmpty)
    }

    @Test func aMidLayerOverThePairIsRefusedEvenWhenAskedFor() {
        let piled = with(Pulled.pair, Worn.cardigan)
        #expect(!Rules.compositionViolations(of: piled).isEmpty)
        for feelsLike in [8.0, 15] {
            let day = Worn.day(.casual, feelsLike)
            #expect(!Rules.isValid(piled, context: day, builtAround: Worn.cardigan), "\(feelsLike)°")
            #expect(!Rules.isValid(with(piled, Worn.jacket), context: day, builtAround: Worn.cardigan))
        }
        let closet = [Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers, Worn.cardigan, Worn.jacket]
        for feelsLike in [8.0, 15] {
            let found = OutfitGenerator().build(
                from: closet, context: Worn.day(.casual, feelsLike), mustInclude: Worn.cardigan, beam: 60,
                isAskedFor: true
            )
            #expect(!found.isEmpty, "\(feelsLike)°")
            #expect(found.allSatisfy { $0.outfit.innerTop == nil }, "\(feelsLike)°")
        }
    }

    /// On a day that swings the tee is judged at the cool end and the two tops, which stay on, at the warm end.
    @Test func onADryDayThatSwings() {
        let day = { (range: ClosedRange<Double>) in
            OutfitContext(
                occasion: .casual, weather: Weather(feelsLikeC: range.lowerBound + 2, dayRange: range), date: Worn.date
            )
        }
        // 13° to 20°: the pair is right for both ends.
        #expect(Rules.isValid(Pulled.pair, context: day(13 ... 20)))
        // 13° to 23°: the mid-weight pair is a step too warm for the afternoon; the thin one needs a jacket for
        // the morning, and with it the tee is still needed.
        #expect(Rules.violations(of: Pulled.pair, context: day(13 ... 23)) == [.tooWarm])
        #expect(Rules.violations(of: Pulled.thinPair, context: day(13 ... 23)) == [.tooCold])
        #expect(Rules.isValid(with(Pulled.thinPair, Pulled.lightJacket), context: day(13 ... 23)))
        // 18° to 28°: the morning could use the tee under the thin henley, but nothing pulled on over a tee
        // stays on through such an afternoon.
        #expect(Rules.violations(of: Pulled.thinPair, context: day(18 ... 28)) == [.tooWarm])
    }

    /// A rain shell is never a layer too many, but its warmth still counts when asking whether the tee is needed.
    @Test func inTheRain() {
        let rain = { (feelsLike: Double, range: ClosedRange<Double>?) in
            OutfitContext(
                occasion: .casual,
                weather: Weather(feelsLikeC: feelsLike, precipitationChance: 0.8, dayRange: range),
                date: Worn.date
            )
        }
        #expect(Rules.isValid(with(Pulled.pair, Pulled.shell), context: rain(15, 13 ... 20)))
        #expect(Rules.violations(of: with(Pulled.pair, Pulled.warmShell), context: rain(15, 13 ... 20))
            == [.unneededLayer])
        // A mild wet day: the shell is the rain cover, the thin henley under it is enough, and the tee isn't needed.
        #expect(Rules.violations(of: with(Pulled.thinPair, Pulled.shell), context: rain(18, nil)) == [.unneededLayer])
        #expect(Rules.isValid(
            with(Outfit(items: [Worn.henley, Worn.chinos, Worn.sneakers]), Pulled.shell),
            context: rain(18, nil)
        ))
    }

    /// What the two tops alone decide, for the search: never a pair whose tee no jacket could make needed.
    @Test func theSearchAsksOnlyForPairsTheDayCanUse() {
        let suits = { (outer: Item, feelsLike: Double) in
            Layering.suits(outer: outer, inner: Worn.whiteTee, context: Worn.day(.casual, feelsLike))
        }
        #expect(suits(Pulled.navyHenley, 8))
        #expect(suits(Pulled.navyHenley, 16.9))
        #expect(!suits(Pulled.navyHenley, 17))
        #expect(suits(Worn.henley, 21.9))
        #expect(!suits(Worn.henley, 22))
        #expect(suits(Worn.blueOxford, 24))
    }
}
