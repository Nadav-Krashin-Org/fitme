import Foundation
import Testing
@testable import FitEngine

/// No short sleeve over a short sleeve. Nadav (2026-12-17), of an olive short-sleeve camp-collar shirt worn open over
/// a short-sleeve striped tee: "I actually really didnt like the green button up shirt over the t shirt", and the
/// rule: "No short over short". A long-sleeve shirt open over a tee, a long sleeve pulled on over a tee and a tee over
/// a long sleeve are still worn.
struct ShortOverShortTests {
    typealias Worn = LayeredCloset
    typealias Short = ShortOverLongCloset

    private let generator = OutfitGenerator()
    private static let rule = OutfitProblem.shortSleeveOverShortSleeve

    /// The outfit he got, piece for piece: the shirt over the tee, jeans, a padded coat and sneakers.
    static let campShirt = Worn.piece("Olive short-sleeve camp-collar shirt", .top, "#5B6140")
    static let stripedTee = Worn.piece("Striped crewneck tee", .top, "#F5F5F2", pattern: .stripe)
    static let paddedCoat = Worn.piece("Black padded coat", .outerwear, "#1B1B1B", warmth: 4)
    static let closet = [campShirt, stripedTee, Worn.jeans, paddedCoat, Worn.sneakers]

    private func clothes(_ tops: Item...) -> Outfit {
        Outfit(items: tops + [Worn.jeans, Worn.sneakers])
    }

    @Test func theShirtOverTheTeeIsNotAPair() {
        #expect(Layering.kind(outer: Self.campShirt, inner: Self.stripedTee) == nil)
        let worn = clothes(Self.campShirt, Self.stripedTee)
        #expect(Rules.compositionViolations(of: worn).contains(Self.rule.violation))
        #expect(Rules.problems(of: worn, context: Worn.day(.casual, 20)).first == Self.rule)
        #expect(!Rules.isValid(Outfit(items: worn.items + [Self.paddedCoat]), context: Worn.day(.casual, 8)))
    }

    /// Every day and every occasion two tops are worn at, the coat or not.
    @Test func theShirtOverTheTeeIsNeverSuggested() {
        for occasion in [Occasion.casual, .travel, .date, .smartCasual, .beach] {
            for feelsLike in stride(from: 0.0, through: 32, by: 2) {
                let all = generator.allOutfits(from: Self.closet, context: Worn.day(occasion, feelsLike))
                #expect(
                    !all.contains { $0.outfit.innerTop != nil },
                    "\(occasion) at \(feelsLike)°: \(all.map(\.outfit.topsAsWorn))"
                )
            }
        }
        // Asked for either top, each is offered alone.
        for piece in [Self.campShirt, Self.stripedTee] {
            let suggested = generator.suggest(
                from: Self.closet, context: Worn.day(.casual, 20), limit: 20, mustInclude: piece
            )
            #expect(!suggested.isEmpty)
            #expect(suggested.allSatisfy { $0.outfit.innerTop == nil })
        }
    }

    /// Swapping the long-sleeve shirt over the tee for the short-sleeve one: left out, and why.
    @Test func aSwapNeverOffersItForTheShirtOver() {
        let outfit = clothes(Worn.blueOxford, Self.stripedTee)
        let day = Worn.day(.casual, 20)
        #expect(Rules.isValid(outfit, context: day))
        let options = generator.swapOptions(
            replacing: Worn.blueOxford, in: outfit, from: Self.closet + [Worn.blueOxford], context: day, rejected: []
        )
        #expect(!options.offered.contains { $0.outfit.top == Self.campShirt })
        let leftOut = options.leftOut.first { $0.version.outfit.contains(Self.campShirt) }
        #expect(leftOut?.reason == .outfit(Self.rule))
        #expect(leftOut?.isTappable == false)
        #expect(leftOut?.version.outfit.topsAsWorn == "Olive short-sleeve camp-collar shirt over Striped crewneck tee")
        // Any other left-out version can still be swapped in anyway: taking the oxford off leaves the tee alone.
        #expect(options.leftOut.filter { !$0.version.outfit.contains(Self.campShirt) }.allSatisfy { $0.isTappable })
    }

    /// Swapping the tank under the short-sleeve shirt for the tee: left out, and why.
    @Test func aSwapNeverOffersItForTheTopUnder() {
        let outfit = clothes(Self.campShirt, Worn.greyTank)
        let day = Worn.day(.casual, 24)
        #expect(Rules.isValid(outfit, context: day))
        let options = generator.swapOptions(
            replacing: Worn.greyTank, in: outfit, from: Self.closet + [Worn.greyTank], context: day, rejected: []
        )
        #expect(!options.offered.contains { $0.outfit.innerTop == Self.stripedTee })
        let leftOut = options.leftOut.first { $0.version.outfit.contains(Self.stripedTee) }
        #expect(leftOut?.reason == .outfit(Self.rule))
        #expect(leftOut?.isTappable == false)
    }

    /// The pair decides, not the reason shown: with the shirt in the laundry the row says so, and still can't be
    /// swapped in.
    @Test func aSwapToItCannotBeTappedWhateverItsReason() {
        var inTheWash = Self.campShirt
        inTheWash.isAvailable = false
        let outfit = clothes(Worn.blueOxford, Self.stripedTee)
        let options = generator.swapOptions(
            replacing: Worn.blueOxford, in: outfit, from: [
                inTheWash,
                Self.stripedTee,
                Worn.blueOxford,
                Worn.jeans,
                Worn.sneakers,
            ],
            context: Worn.day(.casual, 20), rejected: []
        )
        let leftOut = options.leftOut.first { $0.version.outfit.contains(inTheWash) }
        #expect(leftOut?.reason == .inTheLaundry)
        #expect(leftOut?.isTappable == false)
    }

    /// A short-sleeve shirt filed as a mid layer or a jacket is still a short sleeve worn open over the tee. A
    /// sleeveless one over it isn't.
    @Test(arguments: [ItemCategory.midLayer, .outerwear])
    func aShortSleeveFiledAsALayerIsNotWornOverATee(category: ItemCategory) {
        let shirt = Worn.piece("Olive short-sleeve camp-collar shirt", category, "#5B6140")
        let worn = clothes(Self.stripedTee, shirt)
        #expect(Rules.compositionViolations(of: worn).contains(Self.rule.violation))
        #expect(Rules.problems(of: worn, context: Worn.day(.casual, 18)).first == Self.rule)
        let closet = [shirt, Self.stripedTee, Worn.jeans, Worn.sneakers]
        for feelsLike in stride(from: 4.0, through: 30, by: 2) {
            let all = generator.allOutfits(from: closet, context: Worn.day(.casual, feelsLike))
            #expect(!all.contains { $0.outfit.contains(shirt) }, "\(feelsLike)°")
        }
        let vest = Worn.piece("Grey sleeveless fleece", category, "#8A8D91", warmth: 2)
        #expect(!Rules.problems(of: clothes(Self.stripedTee, vest), context: Worn.day(.casual, 14)).contains(Self.rule))
    }

    /// A layer whose name says no sleeve length is long-sleeved for the rule: only a top's sleeve can be set by the
    /// owner, so a jacket read as short couldn't be put right, and jackets and overshirts are long-sleeved as a rule.
    @Test(arguments: [ItemCategory.midLayer, .outerwear])
    func aLayerWhoseSleeveIsUnknownIsWornOverATee(category: ItemCategory) {
        let jacket = Worn.piece("Washed denim shirt jacket", category, "#5A7397", warmth: 2)
        #expect(!Rules.problems(of: clothes(Self.stripedTee, jacket), context: Worn.day(.casual, 14))
            .contains(Self.rule))
        #expect(!Layering.wearsShortOverShort(clothes(Self.stripedTee, jacket)))
    }

    /// An outfit saved before the rule, opened to add an extra: the clothes stay as they are, so no version of it is
    /// offered, and none can be swapped in.
    @Test func anExtraIsNotOfferedOnTheShirtOverTheTee() {
        let worn = clothes(Self.campShirt, Self.stripedTee)
        let bags = [
            Worn.piece("Tan canvas tote", .bag, "#C9B899"), Worn.piece("Black backpack", .bag, "#1B1B1B"),
        ]
        let options = generator.additionOptions(
            of: .bag, to: worn, from: Self.closet + bags, context: Worn.day(.casual, 20)
        )
        #expect(options.offered.isEmpty)
        #expect(options.leftOut.count == bags.count)
        #expect(options.leftOut.allSatisfy { $0.reason == .outfit(Self.rule) && !$0.isTappable })
    }

    /// The layerings he asked for before stay: a long-sleeve shirt open over a tee, a long sleeve pulled on over a
    /// tee, a tee over a long sleeve. A tank isn't a short sleeve: under the short-sleeve shirt it stays a look.
    @Test func theLayeringsHeAskedForStay() {
        #expect(Layering.kind(outer: Worn.blueOxford, inner: Self.stripedTee) == .openShirt)
        #expect(Layering.kind(outer: Worn.linenShirt, inner: Worn.whiteTee) == .openShirt)
        #expect(Layering.kind(outer: Worn.henley, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Short.graphicTee, inner: Short.thinLongTee) == .shortOverLong)
        #expect(Layering.kind(outer: Self.campShirt, inner: Worn.greyTank) == .openShirt)

        let closet = Self.closet + [Worn.blueOxford, Worn.henley, Worn.whiteTee, Worn.greyTank]
        let mild = Set(generator.allOutfits(from: closet, context: Worn.day(.casual, 20)).map(\.outfit.topsAsWorn))
        #expect(mild.contains("Blue oxford shirt over Striped crewneck tee"))
        #expect(mild.contains("Olive henley over White tee"))
        #expect(mild.contains("Olive short-sleeve camp-collar shirt over Grey tank top"))
        #expect(!mild.contains("Olive short-sleeve camp-collar shirt over Striped crewneck tee"))
        #expect(!mild.contains("Olive short-sleeve camp-collar shirt over White tee"))
        let tees = [Short.graphicTee, Short.waffleHenley, Worn.chinos, Worn.sneakers]
        let chilly = Set(generator.allOutfits(from: tees, context: Worn.day(.casual, 15)).map(\.outfit.topsAsWorn))
        #expect(chilly.contains("Black graphic tee over Cream waffle henley"))
    }

    /// A shirt that opens but whose name says no sleeve length ("Washed denim shirt") may be a short-sleeve one, so
    /// it isn't worn open over a tee until the owner sets its sleeve. Over a tank it is.
    @Test func aShirtWhoseSleeveIsUnknownIsNotWornOverATee() {
        let denim = Worn.piece("Washed denim shirt", .top, "#5A7397")
        #expect(denim.sleeve == nil)
        #expect(Layering.kind(outer: denim, inner: Worn.whiteTee) == nil)
        #expect(Layering.kind(outer: denim, inner: Worn.greyTank) == .openShirt)
        var setLong = denim
        setLong.ownerSleeve = .long
        #expect(Layering.kind(outer: setLong, inner: Worn.whiteTee) == .openShirt)
    }

    /// One reading of a sleeve for the rule and for how two tops layer: a henley is long-sleeved unless its words
    /// say otherwise, however a shop filed it, so one typed "t-shirt" is pulled on over a tee, goes under a tee, and
    /// isn't a tee under an open shirt.
    @Test func aHenleyTypedATShirtIsLongSleevedForTheRuleToo() {
        let henley = Item(
            id: "Navy henley", name: "Navy henley", category: .top, subcategory: "t-shirt",
            colors: [ItemColor(hex: "#22304D")], formality: 2, warmth: 1
        )
        #expect(henley.sleeve == .long)
        #expect(Layering.kind(outer: henley, inner: Worn.whiteTee) == .pulledOn)
        #expect(Layering.kind(outer: Short.graphicTee, inner: henley) == .shortOverLong)
        #expect(Layering.kind(outer: Worn.blueOxford, inner: henley) == nil)
    }

    /// Three-quarter sleeves are neither long nor short: a henley that says so, however a shop filed it, has no
    /// known length in the Closet's groups, and layers neither as a long sleeve nor as a short one.
    @Test(arguments: ["Three-quarter-sleeve henley", "3/4 sleeve henley", "¾ sleeve henley"])
    func aThreeQuarterSleeveHenleyHasNoKnownLength(name: String) {
        let henley = Item(
            id: name, name: name, category: .top, subcategory: "t-shirt", colors: [ItemColor(hex: "#22304D")],
            formality: 2, warmth: 1
        )
        #expect(henley.sleeve == nil)
        #expect(Layering.kind(outer: henley, inner: Worn.whiteTee) == nil)
        #expect(Layering.kind(outer: Short.graphicTee, inner: henley) == nil)
    }

    /// A tee with three-quarter sleeves isn't a short sleeve either: no known length, in the Closet's groups and here.
    @Test(arguments: ["Three-quarter-sleeve tee", "3/4 sleeve t-shirt", "¾ sleeve tee"])
    func aThreeQuarterSleeveTeeHasNoKnownLength(name: String) {
        let tee = Item(
            id: name, name: name, category: .top, subcategory: "t-shirt", colors: [ItemColor(hex: "#22304D")],
            formality: 2, warmth: 1
        )
        #expect(tee.sleeve == nil)
        #expect(!Layering.isShortOverShort(outer: Self.campShirt, inner: tee))
    }

    /// The sleeve the owner set wins over the words, both ways.
    @Test func theOwnersSleeveDecides() {
        var shortOxford = Worn.blueOxford
        shortOxford.ownerSleeve = .short
        #expect(Layering.kind(outer: shortOxford, inner: Worn.whiteTee) == nil)
        let namedShort = Worn.piece("Short-sleeve oxford shirt", .top, "#A9C4E0")
        #expect(Layering.kind(outer: namedShort, inner: Worn.whiteTee) == nil)
        var setLong = Self.campShirt
        setLong.ownerSleeve = .long
        #expect(Layering.kind(outer: setLong, inner: Self.stripedTee) == .openShirt)
    }
}
