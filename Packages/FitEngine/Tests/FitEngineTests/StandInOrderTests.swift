import Foundation
import Testing
@testable import FitEngine

/// The order of the closest outfits on a day the closet can't dress the occasion asked for: closest to that
/// occasion's formality first, the occasion's own score between equally close ones. Nadav, 2026-12-15: "Dont rank
/// it from dressiest first, rank it to whatever fits the occasion", and of Formal: "shirt with trousers leads, the
/// usual score breaks ties". Before, a dry 32° Formal day led with a tee and chinos: they were the best date.
struct StandInOrderTests {
    let generator = OutfitGenerator()

    static let sneakers = piece("White sneakers", .shoes, "#F4F4F2", formality: 2)
    static let oxford = piece("White oxford shirt", .top, "#F4F4F2", formality: 4, warmth: 1, fabric: .cotton)
    static let knitPolo = piece("Cream knit polo", .top, "#EDE6D6", formality: 3, warmth: 2)
    static let whiteTee = piece("White tee", .top, "#FFFFFF", formality: 2, warmth: 1, fabric: .cotton)
    static let navyTee = piece("Navy tee", .top, "#22304D", formality: 2, warmth: 1, fabric: .cotton)
    static let trousers = piece("Charcoal trousers", .bottom, "#36383C", formality: 3, warmth: 3)
    static let chinos = piece("Stone chinos", .bottom, "#D8C8A8", formality: 3, warmth: 2, fabric: .cotton)
    static let shorts = piece("Olive cargo shorts", .bottom, "#6B6A4A", formality: 2, warmth: 1, fabric: .cotton)

    /// No dress trousers, dress shoes or tailored jacket: Formal is dressed as a date.
    static let closet = [sneakers, oxford, knitPolo, whiteTee, navyTee, trousers, chinos, shorts]

    let hotDay = OutfitContext(occasion: .formal, weather: Weather(feelsLikeC: 32), date: Fixtures.startDate)

    @Test func onAHotFormalDayTheShirtWithChinosLeads() throws {
        let found = generator.suggest(from: Self.closet, context: hotDay)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .date })
        let lead = try #require(found.first)
        #expect(lead.outfit.top == Self.oxford && lead.outfit.innerTop == nil && lead.outfit.bottom == Self.chinos)
        expectNeverCloser(found, to: .formal)

        // Enough room for every outfit, so both a tee with chinos and a tee with shorts are shown.
        let every = generator.suggest(from: Self.closet, context: hotDay, limit: 30)
        let tees = [Self.whiteTee, Self.navyTee]
        let teeWith = { (bottom: Item) in
            every.firstIndex {
                $0.outfit.top.map(tees.contains) == true && $0.outfit.innerTop == nil && $0.outfit.bottom == bottom
            }
        }
        let withChinos = try #require(teeWith(Self.chinos))
        let withShorts = try #require(teeWith(Self.shorts))
        #expect(withChinos < withShorts)
        expectNeverCloser(every, to: .formal)
    }

    /// The search keeps the outfit that comes closest even when a beam of one would cut its shirt and trousers for
    /// another's before shoes are added: a dress shirt is too dressy for a date until loafers bring it down.
    @Test func theNarrowestBeamStillKeepsTheClosest() throws {
        let loafers = Self.piece("Brown loafers", .shoes, "#6B4A2E", formality: 3)
        let dressShirt = Self.piece("White dress shirt", .top, "#FAFAFA", formality: 5, warmth: 1, fabric: .cotton)
        let blueOxford = Self.piece("Light blue oxford", .top, "#A9C4E4", formality: 4, warmth: 1, fabric: .cotton)
        let closet = [Self.sneakers, loafers, dressShirt, blueOxford, Self.whiteTee, Self.chinos, Self.shorts]

        let found = OutfitGenerator(beamWidth: 1).suggest(from: closet, context: hotDay)
        let lead = try #require(found.first)
        try #require(lead.standIn == .date)
        let every = generator.allOutfits(from: closet, context: hotDay.dressed(as: .date))
        let closest = try #require(every.map { Self.distance($0.outfit, from: .formal) }.min())
        let best = try #require(
            every.filter { Self.distance($0.outfit, from: .formal) < closest + 0.005 }.map { asFormal($0) }.max()
        )
        #expect(isClose(Self.distance(lead.outfit, from: .formal), closest))
        #expect(isClose(asFormal(lead), best))
        #expect(lead.outfit.top == dressShirt)
    }

    /// The shirt with chinos and the shirt with charcoal trousers are as dressy as each other; in the heat the
    /// trousers score lower as Formal, so they come second.
    @Test func equallyCloseOutfitsGoByTheAskedOccasionsScore() throws {
        let found = generator.suggest(from: Self.closet, context: hotDay)
        let withChinos = try #require(found.firstIndex { $0.outfit.id == Self.outfitID(Self.oxford, Self.chinos) })
        let withTrousers = try #require(
            found.firstIndex { $0.outfit.id == Self.outfitID(Self.oxford, Self.trousers) }
        )
        try #require(isClose(
            Self.distance(found[withChinos].outfit, from: .formal),
            Self.distance(found[withTrousers].outfit, from: .formal)
        ))
        try #require(asFormal(found[withChinos]) > asFormal(found[withTrousers]))
        #expect(withChinos == 0)
        #expect(withTrousers == 1)
    }

    /// The order between equally close outfits is their score as the occasion asked for, not as the one they were
    /// found as. Of two shirts with chinos, the white one with black sneakers is the better Formal outfit (black
    /// shoes suit it) and the light blue one with brown suede sneakers the better date: Formal's order wins.
    @Test func equallyCloseOutfitsGoByTheAskedScoreNotTheStandIns() throws {
        let blueOxford = Self.piece("Light blue oxford", .top, "#A9C4E4", formality: 4, warmth: 1)
        let blackSneakers = Self.piece("Black sneakers", .shoes, "#1A1A1A", formality: 2)
        let suedeSneakers = Self.piece("Brown suede sneakers", .shoes, "#6B4A2E", formality: 2)
        let white = Outfit(items: [Self.oxford, Self.chinos, blackSneakers])
        let blue = Outfit(items: [blueOxford, Self.chinos, suedeSneakers])
        let asDate = hotDay.dressed(as: .date)
        let found = [white, blue].map {
            ScoredOutfit(outfit: $0, breakdown: generator.scorer.score($0, context: asDate), coldCause: nil)
        }
        try #require(Occasion.formal.formalityDistance(of: white) == Occasion.formal.formalityDistance(of: blue))
        try #require(asFormal(found[0]) > asFormal(found[1]))
        try #require(found[0].rankScore < found[1].rankScore)

        // Handed over in the date's order, as the search finds them.
        let shown = OutfitGenerator.chosen(
            Array(found.reversed()),
            limit: 2,
            closestTo: hotDay,
            scorer: generator.scorer
        )
        #expect(shown.map(\.id) == [white.id, blue.id])
        #expect(shown.map(\.breakdown) == found.map(\.breakdown))
    }

    /// A loved color moves one of two equally close outfits ahead of the other.
    @Test func lovedColorsOrderOnlyAmongTheEquallyClose() throws {
        let plain = generator.suggest(from: Self.closet, context: hotDay)
        let overTee = { (tee: Item) in
            plain
                .firstIndex {
                    $0.outfit.top == Self.oxford && $0.outfit.innerTop == tee && $0.outfit.bottom == Self.chinos
                }
        }
        let overWhite = try #require(overTee(Self.whiteTee))
        let overNavy = try #require(overTee(Self.navyTee))
        try #require(isClose(asFormal(plain[overWhite]), asFormal(plain[overNavy])))
        // The one the day's tie-break put second is the one whose tee is loved.
        let second = plain[max(overWhite, overNavy)]
        let first = plain[min(overWhite, overNavy)]
        let loved: ColorFamily = second.outfit.innerTop == Self.whiteTee ? .white : .navy

        var day = hotDay
        day.profile = StyleProfile(preferences: StylePreferences(lovedColors: [loved]))
        let tasted = generator.suggest(from: Self.closet, context: day)
        let secondNow = try #require(tasted.firstIndex { $0.id == second.id })
        let firstNow = try #require(tasted.firstIndex { $0.id == first.id })
        #expect(secondNow < firstNow)
        #expect(tasted.first?.id == Self.outfitID(Self.oxford, Self.chinos))
        expectNeverCloser(tasted, to: .formal)
    }

    /// A loved color never moves an outfit ahead of a closer one: the navy tee with shorts outscores the shirt with
    /// chinos as Formal once navy is loved, and is less close, so it still comes after.
    @Test func aLovedColorNeverLiftsAnOutfitAboveACloserOne() throws {
        var day = hotDay
        day.profile = StyleProfile(preferences: StylePreferences(lovedColors: [.navy]))
        // Room for every outfit, so the tee with shorts is shown.
        let every = generator.suggest(from: Self.closet, context: day, limit: 30)
        let lovedIndex = try #require(every.firstIndex { $0.id == Self.outfitID(Self.navyTee, Self.shorts) })
        let closerIndex = try #require(every.firstIndex { $0.id == Self.outfitID(Self.oxford, Self.chinos) })
        let tastedScore = { (outfit: ScoredOutfit) in
            generator.scorer.score(Outfit(items: outfit.outfit.items), context: day).ranked
        }
        try #require(tastedScore(every[lovedIndex]) > tastedScore(every[closerIndex]))
        try #require(
            Self.distance(every[lovedIndex].outfit, from: .formal)
                > Self.distance(every[closerIndex].outfit, from: .formal) + 0.005
        )
        #expect(closerIndex < lovedIndex)
    }

    /// A run asked for in a closet with no sportswear is dressed as a casual day, most casual first: the target is
    /// a run's formality, not a casual day's.
    @Test func aRunDressedAsACasualDayIsMostCasualFirst() throws {
        let closet = OccasionGapTests.everyday
        let run = OutfitContext(occasion: .sport, weather: Weather(feelsLikeC: 15), date: Fixtures.startDate)
        let found = generator.suggest(from: closet, context: run)
        let lead = try #require(found.first)
        try #require(found.allSatisfy { $0.standIn == .casual })
        let every = generator.allOutfits(from: closet, context: run.dressed(as: .casual))
        let closest = try #require(every.map { Self.distance($0.outfit, from: .sport) }.min())
        #expect(isClose(Self.distance(lead.outfit, from: .sport), closest))
        expectNeverCloser(found, to: .sport)
    }

    /// Coats come off indoors: a dressy overcoat doesn't make a knit polo closer to Formal than a shirt under a
    /// parka. A tailored jacket stays on, and counts.
    @Test func aCoatDoesNotMakeAnOutfitCloser() throws {
        let overcoat = Self.piece("Camel overcoat", .outerwear, "#B08A5A", formality: 4, warmth: 4, fabric: .wool)
        let parka = Self.piece("Olive parka", .outerwear, "#5A5E3A", formality: 2, warmth: 4)
        // A warmth-4 coat needs a light (2) piece or heavier under it (`Rules.isTooLightUnderCoat`): the oxford is
        // the heavier kind here, so the shirt under the parka is an outfit.
        let oxford = Self.piece("White oxford shirt", .top, "#F4F4F2", formality: 4, warmth: 2, fabric: .cotton)
        let closet = [oxford, Self.knitPolo, Self.whiteTee, Self.chinos, Self.sneakers, overcoat, parka]
        let cool = OutfitContext(occasion: .formal, weather: Weather(feelsLikeC: 8), date: Fixtures.startDate)

        let found = generator.suggest(from: closet, context: cool, limit: 8)
        try #require(found.allSatisfy { $0.standIn == .date && $0.isWarmEnough })
        let shirtUnderParka = try #require(found.firstIndex {
            $0.outfit.top == oxford && $0.outfit.innerTop == nil && $0.outfit.outerwear == parka
        })
        let poloUnderOvercoat = try #require(found.firstIndex {
            $0.outfit.top == Self.knitPolo && $0.outfit.outerwear == overcoat
        })
        #expect(shirtUnderParka < poloUnderOvercoat)
        expectNeverCloser(found, to: .formal)

        let blazer = Self.piece("Navy blazer", .midLayer, "#22304D", formality: 4, fabric: .wool)
        let tailored = Outfit(items: [Self.knitPolo, blazer, Self.chinos, Self.sneakers])
        let untailored = Outfit(items: [Self.knitPolo, Self.chinos, Self.sneakers, overcoat])
        #expect(Occasion.formal.formalityDistance(of: tailored) < Occasion.formal.formalityDistance(of: untailored))
    }

    /// With nothing warm enough, the warmest come first as before, and closeness orders only among them: the shirt
    /// alone comes closest to Formal, and is left out for being the coldest.
    @Test func onAColdDayTheWarmestComeFirstThenTheClosest() throws {
        let sweater = Self.piece("Grey sweater", .top, "#8E8E8E", formality: 2, warmth: 3)
        let closet = [Self.sneakers, Self.oxford, Self.knitPolo, sweater, Self.navyTee, Self.chinos, Self.trousers]
        let freezing = OutfitContext(occasion: .formal, weather: Weather(feelsLikeC: -5), date: Fixtures.startDate)

        let found = generator.suggest(from: closet, context: freezing)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .date && $0.coldCause == .closet })
        // The sweater is the warmest top, at 3: the warmest band is 2 and up.
        #expect(found.allSatisfy { Rules.upperWarmth(of: $0.outfit) >= 2 })
        #expect(!found.contains { $0.outfit.top == Self.oxford && $0.outfit.innerTop == nil })
        let lead = try #require(found.first)
        #expect(lead.outfit.top == Self.oxford && lead.outfit.innerTop == Self.navyTee)
        expectNeverCloser(found, to: .formal)
    }

    /// Around a piece ("Outfits with this") the closest outfits with it come in the same order.
    @Test func outfitsWithAPieceGoClosestFirstToo() throws {
        let found = generator.suggest(from: Self.closet, context: hotDay, mustInclude: Self.chinos)
        try #require(found.allSatisfy { $0.standIn == .date && $0.outfit.contains(Self.chinos) })
        #expect(found.first?.id == Self.outfitID(Self.oxford, Self.chinos))
        expectNeverCloser(found, to: .formal)
    }

    /// The order is the asked occasion's; what each outfit carries is still what it was found as, so its reasons,
    /// fit note and the replay's checks read it as that occasion.
    @Test func theClosestOutfitsKeepWhatTheyWereFoundAs() throws {
        let found = generator.suggest(from: Self.closet, context: hotDay)
        try #require(!found.isEmpty)
        let asDate = hotDay.dressed(as: .date)
        for outfit in found {
            #expect(outfit.standIn == .date)
            #expect(outfit.breakdown == generator.scorer.score(Outfit(items: outfit.outfit.items), context: asDate))
        }
    }

    /// Around a piece with only cold outfits, the closet isn't said to lack warmth that the search for the closest
    /// outfits finds without the piece. With a beam of one, the usual search keeps the knit polo, too cold for 15°,
    /// over the merino knit; the search steered to Formal keeps the merino, which is warm enough.
    @Test func aColdPieceIsNotBlamedOnTheClosetWhenTheClosestSearchFindsWarmer() throws {
        let merino = Self.piece("Rust merino knit", .top, "#C2502A", formality: 4, warmth: 3)
        let closet = [Self.navyTee, Self.knitPolo, merino, Self.chinos, Self.sneakers]
        let cool = OutfitContext(occasion: .formal, weather: Weather(feelsLikeC: 15), date: Fixtures.startDate)
        let narrow = OutfitGenerator(beamWidth: 1)
        let asDate = cool.dressed(as: .date)
        try #require(narrow.build(from: closet, context: asDate, mustInclude: nil, beam: 1).isEmpty)
        try #require(!narrow.build(from: closet, context: asDate, mustInclude: nil, beam: 1, closeTo: cool).isEmpty)

        let found = narrow.suggest(from: closet, context: cool, mustInclude: Self.navyTee)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .date })
        #expect(Set(found.map(\.coldCause)) == [.pieceAskedFor])
    }

    /// The shoe cap rotates to other shoes only among outfits as close as the capped one: four outfits in white
    /// sneakers and one in black, all as close, show the black pair fourth.
    @Test func theShoeCapTakesOtherShoesAsClose() {
        let shown = OutfitGenerator.diversified(
            Self.sneakerOutfits,
            limit: 5,
            level: { _ in 0 }
        )
        #expect(shown.map(\.id) == ["a1", "a2", "a3", "b", "a4"].map(Self.sneakerOutfitID))
    }

    /// Other shoes from a less close level never come before a closer outfit, whatever the cap.
    @Test func theShoeCapNeverTakesOtherShoesLessClose() {
        let shown = OutfitGenerator.diversified(
            Self.sneakerOutfits,
            limit: 5,
            level: { $0.shoes == Self.blackSneakers ? 1 : 0 }
        )
        #expect(shown.map(\.id) == ["a1", "a2", "a3", "a4", "b"].map(Self.sneakerOutfitID))
    }

    // MARK: Helpers

    static let blackSneakers = piece("Black sneakers", .shoes, "#1A1A1A", formality: 2)

    /// Four outfits in white sneakers scoring 100 down to 97 and one in black at 93, no two sharing a top or a
    /// bottom, and all as right for the day: the black pair is within the cap's margin of the fourth white one.
    static let sneakerOutfits: [ScoredOutfit] = [("a1", 100.0), ("a2", 99), ("a3", 98), ("a4", 97), ("b", 93)]
        .map { name, ranked in
            let outfit = sneakerOutfit(name)
            var breakdown = OutfitScorer().score(outfit, context: Fixtures.context(.casual))
            (breakdown.ranked, breakdown.kit, breakdown.weather, breakdown.shoes) = (ranked, 1, 1, 1)
            return ScoredOutfit(outfit: outfit, breakdown: breakdown)
        }

    static func sneakerOutfit(_ name: String) -> Outfit {
        Outfit(items: [
            piece("\(name) top", .top, "#F4F4F2", formality: 2),
            piece("\(name) bottom", .bottom, "#22304D", formality: 2),
            name == "b" ? blackSneakers : sneakers,
        ])
    }

    static func sneakerOutfitID(_ name: String) -> String {
        sneakerOutfit(name).id
    }

    /// How far the outfit as worn indoors is from the occasion's formality, worked out here apart from the engine:
    /// the tops, one-piece, bottom and shoes, and a tailored jacket; no coat, and no sweater or hoodie over the top.
    static func distance(_ outfit: Outfit, from occasion: Occasion) -> Double {
        let worn = outfit.items.filter { piece in
            [.top, .onePiece, .bottom, .shoes].contains(piece.category)
                || (piece.category == .midLayer && piece.formality >= 4)
        }
        let mean = Double(worn.map(\.formality).reduce(0, +)) / Double(worn.count)
        return abs(mean - occasion.targetFormality)
    }

    private func expectNeverCloser(
        _ outfits: [ScoredOutfit],
        to occasion: Occasion,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let distances = outfits.map { Self.distance($0.outfit, from: occasion) }
        for (index, pair) in zip(distances, distances.dropFirst()).enumerated() {
            #expect(
                pair.1 > pair.0 - 0.005,
                "\(outfits[index + 1].id) after \(outfits[index].id)",
                sourceLocation: sourceLocation
            )
        }
    }

    /// What the outfit is ordered by as Formal: its score as the occasion asked for, taste included.
    private func asFormal(_ outfit: ScoredOutfit) -> Double {
        var day = hotDay
        day.profile = nil
        return generator.scorer.score(Outfit(items: outfit.outfit.items), context: day).ranked
    }

    private static func outfitID(_ top: Item, _ bottom: Item) -> String {
        Outfit(items: [top, bottom, sneakers]).id
    }

    private static func piece(
        _ name: String,
        _ category: ItemCategory,
        _ hex: String,
        formality: Int,
        warmth: Int = 2,
        fabric: Fabric? = nil
    ) -> Item {
        Item(
            id: name,
            name: name,
            category: category,
            colors: [ItemColor(hex: hex)],
            formality: formality,
            warmth: warmth,
            fabric: fabric
        )
    }
}
