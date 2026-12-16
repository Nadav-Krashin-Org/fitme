import Foundation
import Testing
@testable import FitEngine

/// A piece's back counts where it is seen: in the outfit as worn, or once the layers over it come off. Each test
/// changes only a back look, so the front alone would leave its result as it was.
struct BackLookTests {
    typealias Worn = LayeredCloset
    private let scorer = OutfitScorer()
    private let day = LayeredCloset.day(.casual, 20)

    private static let graphic = BackLook(pattern: .graphic, isStatement: false)
    private static let statement = BackLook(pattern: .solid, isStatement: true)
    /// A plain white tee with a large print on its back.
    private static let printedTee = Worn.whiteTee.withBack(graphic)
    private static let stripedTrousers = Worn.piece("Striped trousers", .bottom, "#22304D", warmth: 2, pattern: .stripe)

    private func score(_ pieces: Item...) -> ScoreBreakdown {
        scorer.score(Outfit(items: pieces), context: day)
    }

    // MARK: Scores

    @Test func aGraphicBackWithStripedTrousersScoresLower() {
        let plain = score(Worn.whiteTee, Self.stripedTrousers, Worn.sneakers)
        let printed = score(Self.printedTee, Self.stripedTrousers, Worn.sneakers)

        #expect(plain.pattern == 1)
        #expect(printed.pattern == 0.4)
        #expect(printed.total < plain.total)
    }

    /// The jacket hides the print as worn, and comes off indoors.
    @Test func theSameTeeUnderAJacketStillCounts() {
        let printed = score(Worn.jacket, Self.printedTee, Self.stripedTrousers, Worn.sneakers)
        #expect(printed.pattern == 0.4)

        let underBoth = score(Worn.jacket, Worn.cardigan, Self.printedTee, Self.stripedTrousers, Worn.sneakers)
        #expect(underBoth.pattern == 0.4)
    }

    /// The back of a tee worn under a shirt is never seen: the shirt stays on.
    @Test func aGraphicBackOnATopUnderAnotherTopDoesntCount() {
        let plain = score(Worn.blueOxford, Worn.whiteTee, Self.stripedTrousers, Worn.sneakers)
        let printed = score(Worn.blueOxford, Self.printedTee, Self.stripedTrousers, Worn.sneakers)

        #expect(printed == plain)
    }

    /// A one-piece is the base garment, as a top is: its back shows unless a layer is over it, and then once the
    /// layer comes off.
    @Test func aDressesBackCountsLikeATops() {
        let stripedFlats = Worn.piece("Striped flats", .shoes, "#F5F5F2", warmth: 2, pattern: .stripe)
        let dress = Worn.dress.withBack(Self.graphic)

        #expect(score(Worn.dress, stripedFlats).pattern == 1)
        #expect(score(dress, stripedFlats).pattern == 0.4)
        #expect(score(Worn.cardigan, dress, stripedFlats).pattern == 0.4)
    }

    /// The print is seen with the jacket off, the jacket's loud back with it on: never the two at once, so each
    /// picture is judged whole. The lowest of each score across the pictures would call this outfit both busy
    /// (0.4) and overloaded (0.4).
    @Test func theWorstSinglePictureDecidesNotTheWorstOfEachScore() {
        let loudJacket = Worn.jacket.withBack(Self.statement)
        let loudSneakers = Worn.piece("Red sneakers", .shoes, "#B83A32", warmth: 2, statement: true)

        let worn = score(loudJacket, Self.printedTee, Self.stripedTrousers, loudSneakers)

        // Jacket off: the print with the stripes (0.4), one statement. Jacket on: one pattern, two statements
        // (1 and 0.4). The first costs more of the total, by the weights.
        #expect(worn.pattern == 0.4)
        #expect(worn.statement == 1)
    }

    /// A jacket with a printed front and a plain back over a tee with a printed back: from the front one print,
    /// from behind none, with the jacket off one. Counting either side of every piece would find two.
    @Test func aBoldFrontAndABoldBackNeverSeenTogetherAreNotTwoPatterns() {
        var jacket = Worn.jacket.withBack(BackLook(pattern: .solid, isStatement: false))
        jacket.pattern = .graphic

        #expect(score(jacket, Self.printedTee, Worn.chinos, Worn.sneakers).pattern == 1)
    }

    @Test(arguments: [Occasion.casual, .date, .work, .travel])
    func aPieceWithNoBackLookScoresByItsFrontAlone(occasion: Occasion) {
        let context = Fixtures.context(occasion)
        for suggestion in OutfitGenerator().suggest(from: Fixtures.closet, context: context, limit: 20) {
            let items = suggestion.outfit.items
            #expect(suggestion.breakdown.pattern == OutfitScorer.patternBalance(items))
            #expect(suggestion.breakdown.statement == OutfitScorer.statementBudget(items))
        }
    }

    // MARK: Dress code

    /// A graphic tee is left out of a date and the office by its front. A plain one with a print on its back is
    /// left out as the top that's seen, and can still be the tee under a shirt, whose back never shows.
    @Test(arguments: [Occasion.date, .smartCasual])
    func aGraphicBackIsRefusedOnlyWhereItCanShow(occasion: Occasion) {
        let context = Worn.day(occasion, 20)
        let shirt = Worn.blueOxford.withBack(Self.graphic)

        #expect(Rules.isEligible(shirt, for: context))
        #expect(Rules.violations(of: Outfit(items: [Worn.blueOxford, Worn.chinos, Worn.loafers]), context: context)
            .isEmpty)
        #expect(Rules.violations(of: Outfit(items: [shirt, Worn.chinos, Worn.loafers]), context: context)
            == [.occasionMismatch])
        // Under a jacket too: it comes off.
        let jacket = Worn.piece("Navy blazer", .midLayer, "#22304D", formality: 3, warmth: 2)
        #expect(Rules.violations(of: Outfit(items: [jacket, shirt, Worn.chinos, Worn.loafers]), context: context)
            .contains(.occasionMismatch))

        let under = Outfit(items: [Worn.blueOxford, Self.printedTee, Worn.chinos, Worn.loafers])
        #expect(under.innerTop == Self.printedTee)
        #expect(Rules.violations(of: under, context: context) == Rules.violations(of: Worn.pair, context: context))
        #expect(!Rules.violations(of: under, context: context).contains(.occasionMismatch))
    }

    /// The office also leaves out a statement top, so a back that draws the eye is refused there, and only there.
    @Test func aStatementBackIsRefusedAtWorkAndWornOnADate() {
        let shirt = Worn.blueOxford.withBack(Self.statement)
        let outfit = Outfit(items: [shirt, Worn.chinos, Worn.loafers])

        #expect(Rules.isEligible(shirt, for: Worn.day(.work, 20)))
        #expect(Rules.violations(of: outfit, context: Worn.day(.work, 20)) == [.occasionMismatch])
        #expect(Rules.violations(of: outfit, context: Worn.day(.date, 20)).isEmpty)
        // The rule is about tops: loud trousers go to the office from either side, as before.
        let trousers = Worn.chinos.withBack(Self.statement)
        #expect(Rules.violations(
            of: Outfit(items: [Worn.blueOxford, trousers, Worn.loafers]),
            context: Worn.day(.work, 20)
        ).isEmpty)
    }

    /// The search never offers it as the top that's seen, and still finds it under the shirt.
    @Test func onADateATeeWithAPrintedBackIsOnlyWornUnderAShirt() {
        let closet = [Self.printedTee, Worn.blueOxford, Worn.chinos, Worn.loafers]
        let plainCloset = [Worn.whiteTee, Worn.blueOxford, Worn.chinos, Worn.loafers]
        let context = Worn.day(.date, 18)
        let tops = { (closet: [Item]) in
            Set(OutfitGenerator().suggest(from: closet, context: context, limit: 20).map(\.outfit.topsAsWorn))
        }

        #expect(tops(plainCloset) == ["Blue oxford shirt over White tee", "Blue oxford shirt", "White tee"])
        #expect(tops(closet) == ["Blue oxford shirt over White tee", "Blue oxford shirt"])
        // Asked for, it is found the one way it can be worn.
        let asked = OutfitGenerator().suggest(from: closet, context: context, mustInclude: Self.printedTee)
        #expect(asked.map(\.outfit.topsAsWorn) == ["Blue oxford shirt over White tee"])
    }

    /// Shirts that can't be the top that's seen don't use up the few pairs a search tries: seven of them, better
    /// by their fronts than the one shirt that can be worn, left that shirt's pair untried.
    @Test func shirtsLeftOutForTheirBacksDontCrowdOutAPairThatCanBeWorn() {
        let printedShirts = (1 ... 7).map {
            Worn.piece("Blue oxford shirt \($0)", .top, "#A9C4E0", formality: 3, warmth: 2).withBack(Self.graphic)
        }
        let plainShirt = Worn.piece("Red linen shirt", .top, "#B83A32", formality: 3)
        let closet = printedShirts + [plainShirt, Worn.whiteTee, Worn.navyTee, Worn.chinos, Worn.loafers]

        let offered = OutfitGenerator().suggest(from: closet, context: Worn.day(.date, 18), limit: 20)

        #expect(offered.map(\.outfit.topsAsWorn).contains("Red linen shirt over White tee"))
        #expect(offered.allSatisfy { $0.outfit.top?.backLook == nil })
    }

    // MARK: The search

    /// With room for one base only, the search keeps the better of two tees with the striped trousers. The cream
    /// tee is the better by its front; with a print on its back it clashes with the stripes, and the grey one is
    /// kept.
    @Test func aNarrowSearchKeepsTheTeeWhoseBackDoesntClash() {
        let cream = Worn.piece("Cream tee", .top, "#EFE8D8")
        let grey = Worn.piece("Grey tee", .top, "#3C3F45")
        let found = { (tee: Item) in
            OutfitGenerator(beamWidth: 1)
                .suggest(from: [tee, grey, Self.stripedTrousers, Worn.sneakers], context: Worn.day(.casual, 24))
                .map(\.outfit.topsAsWorn)
        }

        #expect(found(cream) == ["Cream tee"])
        #expect(found(cream.withBack(Self.graphic)) == ["Grey tee"])
    }

    // MARK: Extras

    /// One statement at most in a picture: a loud bag isn't added to a tee whose back is one.
    @Test func aStatementExtraIsLeftOffWhereABackIsTheStatement() {
        let bag = Wardrobe.extra("bag", .bag, statement: true)
        let plain = Outfit(items: [Worn.whiteTee, Worn.chinos, Worn.sneakers])
        let loud = Outfit(items: [Worn.whiteTee.withBack(Self.statement), Worn.chinos, Worn.sneakers])

        #expect(Finishing.suits(bag, plain, context: day))
        #expect(!Finishing.suits(bag, loud, context: day))
        #expect(!Finishing.mayStillSuit(bag, loud, context: day))
        // Under a jacket as well: it is seen beside the bag once the jacket is off.
        let covered = Outfit(items: [Worn.jacket] + loud.items)
        #expect(!Finishing.suits(bag, covered, context: Worn.day(.casual, 12)))
    }

    /// A patterned scarf goes with a tee whose printed back is under a shirt: no picture shows both. Going by
    /// either side of every piece would leave the scarf off.
    @Test func aPatternedExtraGoesWithABackThatNeverShows() {
        let scarf = Wardrobe.extra("scarf", .scarf, pattern: .check)
        let cool = Worn.day(.casual, 12)
        let under = Outfit(items: [Worn.jacket, Worn.blueOxford, Self.printedTee, Worn.chinos, Worn.sneakers])
        let seen = Outfit(items: [Worn.jacket, Self.printedTee, Worn.chinos, Worn.sneakers])

        #expect(Finishing.suits(scarf, under, context: cool))
        #expect(!Finishing.suits(scarf, seen, context: cool))
    }

    // MARK: Trips

    /// Trousers and a jacket repeat on a trip unless they are a statement; a loud back makes them one.
    @Test(arguments: [ItemCategory.bottom, .outerwear, .midLayer, .shoes])
    func aStatementBackIsWornOnceBetweenWashes(category: ItemCategory) {
        let piece = makeItem("piece", category, [Wardrobe.navy])

        #expect(!piece.isWornOncePerCycle)
        #expect(piece.withBack(Self.statement).isWornOncePerCycle)
        #expect(!piece.withBack(Self.graphic).isWornOncePerCycle)
    }

    /// A bag's back look, left from when the piece was filed as a top, counts for nothing anywhere.
    @Test func anExtrasBackIsNotConsidered() {
        let bag = makeItem("bag", .bag, [Wardrobe.navy]).withBack(Self.statement)
        #expect(!bag.isWornOncePerCycle)
        #expect(!ItemCategory.bag.isSeenFromBehind)
        #expect(!bag.seenFromBehind.isStatement)
        #expect(ItemCategory.allCases.filter(\.isSeenFromBehind) == [
            .outerwear,
            .midLayer,
            .top,
            .onePiece,
            .bottom,
            .shoes,
        ])
    }

    // MARK: Before you buy

    /// A plain tee in a shop stands in for an owned plain tee, and not for one with a print across its back: the
    /// owned one is kept out of dates and the office, so the new one would make outfits it can't.
    @Test func aPieceWhoseBackLooksItsOwnWayIsNotLikeAPlainOne() {
        let shopTee = Worn.piece("Shop tee", .top, "#F5F5F2")

        #expect(ClosetAnalyzer.playingTheSamePart(in: [Worn.whiteTee], as: shopTee) == [Worn.whiteTee])
        #expect(ClosetAnalyzer.playingTheSamePart(in: [Self.printedTee], as: shopTee).isEmpty)
        // Two tees with the same print on the back are kept out of the same days: they are alike.
        let another = Worn.piece("Tour tee", .top, "#F5F5F2").withBack(Self.graphic)
        #expect(ClosetAnalyzer.playingTheSamePart(in: [Self.printedTee], as: another) == [Self.printedTee])
        // A back read as the same as the front changes nothing.
        let plainBoth = Worn.whiteTee.withBack(BackLook(pattern: .solid, isStatement: false))
        #expect(ClosetAnalyzer.playingTheSamePart(in: [plainBoth], as: shopTee) == [plainBoth])
    }

    // MARK: Stored

    @Test func aPieceStoredBeforeBackLooksHasNone() throws {
        let old = """
        {"id":"t","name":"Tee","category":"top","colors":[{"hex":"#FFFFFF"}],"formality":2,"warmth":1}
        """
        #expect(try JSONDecoder().decode(Item.self, from: Data(old.utf8)).backLook == nil)
    }

    @Test func aBackLookIsStoredWithThePiece() throws {
        let stored = try JSONEncoder().encode(Self.printedTee)
        let read = try JSONDecoder().decode(Item.self, from: stored)

        #expect(read.backLook == Self.graphic)
        #expect(read.hasSameTags(as: Self.printedTee))
        // A piece without one is stored as it always was.
        let plain = try String(data: JSONEncoder().encode(Worn.whiteTee), encoding: .utf8)
        #expect(plain?.contains("backLook") == false)
    }
}

extension Item {
    /// The same piece with this look on its back.
    func withBack(_ look: BackLook) -> Item {
        var item = self
        item.backLook = look
        return item
    }
}
