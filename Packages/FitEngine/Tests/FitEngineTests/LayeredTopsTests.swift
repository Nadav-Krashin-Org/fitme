import Foundation
import Testing
@testable import FitEngine

/// An outfit with two tops: which is worn over which is part of the outfit, kept through `items`, `id` and stored ids.
struct LayeredOutfitTests {
    typealias Worn = LayeredCloset

    @Test func aPairKeepsItsOrder() {
        let pair = Outfit(items: [Worn.sneakers, Worn.blueOxford, Worn.chinos, Worn.whiteTee])
        #expect(pair.top == Worn.blueOxford)
        #expect(pair.innerTop == Worn.whiteTee)
        #expect(pair.items == [Worn.blueOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        #expect(pair.id == "Blue oxford shirt+White tee+Beige chinos+White sneakers")

        // The ids alone would sort the other way round: "Blue…" before "White…" is the order given, not the alphabet.
        let other = Outfit(items: [Worn.whiteTee, Worn.blueOxford, Worn.chinos, Worn.sneakers])
        #expect(other.top == Worn.whiteTee)
        #expect(other.innerTop == Worn.blueOxford)
        #expect(other.id == "White tee+Blue oxford shirt+Beige chinos+White sneakers")
        #expect(other != pair)
    }

    @Test func aJacketStaysOutermostOverAPair() {
        let outfit = Outfit(items: [Worn.blueOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers, Worn.jacket])
        #expect(outfit.items == [Worn.jacket, Worn.blueOxford, Worn.whiteTee, Worn.chinos, Worn.sneakers])
    }

    @Test func storedIDsGiveBackTheSameOuterAndInner() throws {
        let closet = Dictionary(uniqueKeysWithValues: (Worn.basics + [Worn.jacket]).map { ($0.id, $0) })
        for outfit in [Worn.pair, Outfit(items: Worn.pair.items + [Worn.jacket])] {
            let stored = outfit.allItems.map(\.id)
            let rebuilt = try #require(Outfit(orderedIDs: stored) { closet[$0] })
            #expect(rebuilt.top == Worn.blueOxford)
            #expect(rebuilt.innerTop == Worn.whiteTee)
            #expect(rebuilt.id == outfit.id)
        }
        // A piece deleted since is left out; the rest keep their roles.
        let withoutChinos = try #require(
            Outfit(orderedIDs: Worn.pair.items.map(\.id)) { $0 == Worn.chinos.id ? nil : closet[$0] }
        )
        #expect(withoutChinos.items == [Worn.blueOxford, Worn.whiteTee, Worn.sneakers])
    }

    @Test func aListThatNamesAPieceTwiceIsNotAnOutfit() {
        let closet = Dictionary(uniqueKeysWithValues: Worn.basics.map { ($0.id, $0) })
        let twice = [Worn.blueOxford.id, Worn.blueOxford.id, Worn.chinos.id, Worn.sneakers.id]
        #expect(Outfit(orderedIDs: twice) { closet[$0] } == nil)
        let worn = Outfit(items: [Worn.blueOxford, Worn.blueOxford, Worn.chinos, Worn.sneakers])
        #expect(!Rules.compositionViolations(of: worn).isEmpty)
        #expect(!Rules.isValid(worn, context: Worn.day(.casual, 18)))
    }

    /// Outfits with one top are stored all over (saved, worn, trip days, hidden): their ids must stay as they were.
    @Test func oneTopOutfitsKeepTheirIDs() {
        #expect(Fixtures.outfit("s01", "b04", "t07").id == "t07+b04+s01")
        #expect(Fixtures.outfit("s02", "o03", "b06", "m02", "t08").id == "o03+m02+t08+b06+s02")
        #expect(Fixtures.outfit("s05", "d03").id == "d03+s05")
        let stored = ["o03", "m02", "t08", "b06", "s02"]
        #expect(Outfit(orderedIDs: stored, item: Fixtures.item)?.id == "o03+m02+t08+b06+s02")
        #expect(Outfit(orderedIDs: stored.reversed(), item: Fixtures.item)?.id == "o03+m02+t08+b06+s02")
    }

    @Test func theLookIsTheTopThatIsSeen() {
        #expect(Worn.pair.baseKey == Worn.blueOxford.id)
        #expect(ClosetAnalyzer.lookKey(Worn.pair) == "Blue oxford shirt+Beige chinos+White sneakers")
        #expect(PackingOptimizer.oncePerCycle(Worn.pair) == ["Blue oxford shirt", "White tee"])
    }

    @Test func replacingATopKeepsItsPlace() {
        #expect(Outfit(items: Worn.pair.clothes(replacing: Worn.blueOxford, with: Worn.chambray)).topsAsWorn
            == "Chambray shirt over White tee")
        #expect(Outfit(items: Worn.pair.clothes(replacing: Worn.whiteTee, with: Worn.navyTee)).topsAsWorn
            == "Blue oxford shirt over Navy tee")
        #expect(Outfit(items: Worn.pair.clothes(replacing: Worn.whiteTee, with: nil)).topsAsWorn == "Blue oxford shirt")
    }
}

/// Which two tops may be worn together, and when.
struct LayeredRulesTests {
    typealias Worn = LayeredCloset

    private func outfit(_ tops: Item...) -> Outfit {
        Outfit(items: tops + [Worn.chinos, Worn.sneakers])
    }

    @Test func anOpenShirtOverATeeIsAnOutfit() {
        #expect(Rules.compositionViolations(of: Worn.pair).isEmpty)
        #expect(Rules.violations(of: Worn.pair, context: Worn.day(.casual, 18)).isEmpty)
        #expect(Rules.compositionViolations(of: outfit(Worn.linenShirt, Worn.greyTank)).isEmpty)
    }

    @Test func otherPairsOfTopsAreRefused() {
        let refused = [
            outfit(Worn.whiteTee, Worn.blueOxford), // a tee over a shirt
            outfit(Worn.whiteTee, Worn.navyTee),
            outfit(Worn.blueOxford, Worn.chambray),
            outfit(Worn.henley, Worn.navyTee), // a tee that doesn't show under the henley (`PulledOnKindTests`)
            outfit(Worn.blueOxford, Worn.whiteTee, Worn.navyTee),
            Outfit(items: [Worn.blueOxford, Worn.whiteTee, Worn.dress, Worn.sneakers]),
            Outfit(items: [Worn.blueOxford, Worn.whiteTee, Worn.sneakers]),
        ]
        for outfit in refused {
            #expect(!Rules.compositionViolations(of: outfit).isEmpty, "\(outfit.id)")
            #expect(!Rules.isValid(outfit, context: Worn.day(.casual, 18)), "\(outfit.id)")
        }
    }

    @Test func theTeeUnderIsThePlainOne() {
        let polo = Worn.piece("Green polo", .top, "#2F5D3A")
        let warmTee = Worn.piece("Heavy tee", .top, "#F5F5F2", warmth: 2)
        let loudTee = Worn.piece("Neon tee", .top, "#D9F03C", statement: true)
        let stripedTee = Worn.piece("Striped tee", .top, "#F5F5F2", pattern: .stripe)
        let checkShirt = Worn.piece("Check flannel shirt", .top, "#8C3B2E", warmth: 2, pattern: .check)
        let heavyShirt = Worn.piece("Heavy flannel shirt", .top, "#8C3B2E", warmth: 3)
        let dressyTee = Worn.piece("Silk tee", .top, "#111111", formality: 4)
        let campShirt = Worn.piece("Floral camp shirt", .top, "#C96F4A", pattern: .floral, statement: true)

        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: polo))
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: warmTee))
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: loudTee))
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: dressyTee))
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: Worn.linenShirt))
        #expect(!Layering.isAllowed(outer: heavyShirt, inner: Worn.whiteTee))
        #expect(!Layering.isAllowed(outer: checkShirt, inner: stripedTee))
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: Worn.blueOxford))
        // One pattern is fine, and so is a statement shirt over a quiet top: over a tank, since a short-sleeve camp
        // shirt isn't worn over a tee (`ShortOverShortTests`).
        #expect(Layering.isAllowed(outer: Worn.blueOxford, inner: stripedTee))
        #expect(Layering.isAllowed(outer: checkShirt, inner: Worn.whiteTee))
        #expect(Layering.isAllowed(outer: campShirt, inner: Worn.greyTank))
    }

    /// Under goes a tee or a tank by its words, not anything short-sleeved. Graphic and striped tees go under a
    /// plain shirt: a real look. Sportswear doesn't: a marathon tee under an oxford isn't one.
    @Test func onlyATeeOrATankGoesUnder() {
        let under = { (name: String, pattern: ItemPattern, tags: Set<StyleTag>) -> Bool in
            var inner = Worn.piece(name, .top, "#F5F5F2", pattern: pattern)
            inner.styleTags = tags
            return Layering.isAllowed(outer: Worn.blueOxford, inner: inner)
        }
        #expect(under("White t-shirt", .solid, []))
        #expect(under("Ribbed tank top", .solid, []))
        #expect(under("Band graphic tee", .graphic, []))
        #expect(under("Breton stripe tee", .stripe, []))
        #expect(!under("Short-sleeve henley", .solid, []))
        #expect(!under("Short-sleeve blouse", .solid, []))
        #expect(!under("Short-sleeve camp shirt", .solid, []))
        #expect(!under("Sleeveless knit top", .solid, []))
        #expect(!under("Marathon finisher tee", .graphic, [.sporty]))
        #expect(!under("Training tank", .solid, [.sporty]))
        // A sleeve the owner set doesn't make a shirt a tee.
        var plain = Worn.piece("White shirt", .top, "#F5F5F2")
        plain.ownerSleeve = .short
        #expect(!Layering.isAllowed(outer: Worn.blueOxford, inner: plain))
    }

    @Test(arguments: [Occasion.casual, .travel, .date, .smartCasual, .beach])
    func itBelongsWhereATeeMayShow(occasion: Occasion) {
        #expect(!Rules.violations(of: Worn.pair, context: Worn.day(occasion, 20)).contains(.occasionMismatch))
        #expect(Layering.suits(outer: Worn.blueOxford, inner: Worn.whiteTee, context: Worn.day(occasion, 20)))
    }

    @Test(arguments: [Occasion.work, .formal, .sport, .hike])
    func itIsNotForWorkAFormalEventOrExercise(occasion: Occasion) {
        #expect(Rules.violations(of: Worn.pair, context: Worn.day(occasion, 20)).contains(.occasionMismatch))
        #expect(!Layering.suits(outer: Worn.blueOxford, inner: Worn.whiteTee, context: Worn.day(occasion, 20)))
    }

    /// The two tops together get none of the step of slack a single top has in the heat.
    @Test func theTwoTopsTogetherMustSuitTheHeat() {
        let hot = Worn.day(.casual, 32)
        #expect(Rules.violations(of: Worn.pair, context: hot) == [.tooWarm])
        #expect(Rules.violations(of: outfit(Worn.blueOxford, Worn.greyTank), context: hot) == [.tooWarm])
        #expect(Rules.isValid(outfit(Worn.linenShirt, Worn.greyTank), context: hot))
        #expect(Rules.isValid(outfit(Worn.linenShirt, Worn.whiteTee), context: hot))
        #expect(Rules.isValid(outfit(Worn.blueOxford), context: hot), "one warmth-2 top keeps its step of slack")
        #expect(Rules.isValid(Worn.pair, context: Worn.day(.casual, 24)))
        // On a day that swings, the warm end decides: the tops stay on.
        let swing = OutfitContext(
            occasion: .casual, weather: Weather(feelsLikeC: 20, dayRange: 18 ... 30), date: Worn.date
        )
        #expect(Rules.violations(of: Worn.pair, context: swing).contains(.tooWarm))
    }

    @Test func aJacketGoesOverThePairAndAMidLayerDoesNot() {
        let cool = Worn.day(.casual, 14)
        #expect(Rules.isValid(Outfit(items: Worn.pair.items + [Worn.jacket]), context: cool))
        let piled = Outfit(items: Worn.pair.items + [Worn.cardigan])
        #expect(!Rules.compositionViolations(of: piled).isEmpty)
        #expect(!Rules.isValid(piled, context: cool))
        #expect(!Rules.isValid(Outfit(items: piled.items + [Worn.jacket]), context: Worn.day(.casual, 8)))
    }

    /// The open shirt isn't a layer that has to earn its warmth: at 22° the tee alone is warm enough, and the shirt
    /// over it is still offered.
    @Test func theOpenShirtIsNotJudgedAsALayerTheDayDoesNotNeed() {
        let warm = Worn.day(.casual, 22)
        #expect(Rules.isValid(outfit(Worn.whiteTee), context: warm))
        #expect(Rules.isValid(Worn.pair, context: warm))
    }

    /// The tee under a shirt is out of the wind like any top under a layer, so it isn't marked down for a day a tee
    /// alone would be thin for.
    @Test func theTeeUnderIsJudgedAsUnderALayer() {
        let cool = Worn.day(.casual, 15)
        #expect(OutfitScorer.piecesFit(outfit(Worn.whiteTee), context: cool, layered: false) < 1)
        #expect(OutfitScorer.piecesFit(Worn.pair, context: cool, layered: false) == 1)
    }
}
