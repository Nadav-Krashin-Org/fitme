import Foundation
import Testing
@testable import FitEngine

/// When the closet can't dress the occasion at all (`Rules.occasionGap`), the closest outfits it makes instead,
/// found as the first occasion down the step-down table that dresses the day (`Occasion.standIns`). Nadav,
/// 2026-12-15: "Keep Formal strict" and "Show the outfits it can make and show a note".
struct StandInTests {
    let generator = OutfitGenerator()
    let everyday = OccasionGapTests.everyday

    /// An everyday closet on a Formal day: outfits, every one marked with the occasion it was found as, and each
    /// one right for that occasion and not for Formal.
    @Test func aFormalDayInAnEverydayClosetGetsTheClosestOutfits() throws {
        let day = context(.formal)
        let found = generator.suggest(from: everyday, context: day)
        try #require(!found.isEmpty)
        let standIn = try #require(found.first?.standIn)
        #expect(Occasion.formal.standIns.contains(standIn))
        #expect(found.allSatisfy { $0.standIn == standIn })
        for outfit in found {
            let clothes = Outfit(items: outfit.outfit.items)
            #expect(Rules.isValid(clothes, context: day.dressed(as: standIn)), "\(outfit.id)")
            #expect(!Rules.isValid(clothes, context: day), "\(outfit.id)")
        }
        #expect(generator.strictSuggestions(from: everyday, context: day).isEmpty)
    }

    /// The table, not the nearest by formality: a closet that dresses both a date and smart casual stands in as a
    /// date for Formal, the first step down.
    @Test func theFirstOccasionDownTheTableIsTaken() throws {
        let day = context(.formal)
        try #require(!generator.strictSuggestions(from: everyday, context: day.dressed(as: .date)).isEmpty)
        try #require(!generator.strictSuggestions(from: everyday, context: day.dressed(as: .smartCasual)).isEmpty)
        let found = generator.suggest(from: everyday, context: day)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .date })
    }

    /// A run in a closet with no sportswear is dressed as a casual day: the only step down from a run.
    @Test func aRunWithoutWorkoutKitIsDressedAsACasualDay() throws {
        let found = generator.suggest(from: everyday, context: context(.sport))
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .casual })
    }

    /// The steps down from each occasion, as Nadav's plan set them out.
    @Test func theStepDownTable() {
        #expect(Occasion.formal.standIns == [.date, .smartCasual, .work, .casual])
        #expect(Occasion.date.standIns == [.smartCasual, .casual])
        #expect(Occasion.work.standIns == [.smartCasual, .casual])
        for occasion in [Occasion.smartCasual, .beach, .sport, .hike, .travel] {
            #expect(occasion.standIns == [.casual], "\(occasion)")
        }
        #expect(Occasion.casual.standIns.isEmpty)
    }

    /// A closet that can dress the occasion gets its own outfits, unmarked.
    @Test func aClosetThatCanDressTheOccasionGetsItsOwnOutfits() throws {
        let closet = everyday + [OccasionGapTests.oxfords, OccasionGapTests.woolTrousers, OccasionGapTests.blazer]
        let found = generator.suggest(from: closet, context: context(.formal))
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == nil })
        #expect(found == generator.strictSuggestions(from: closet, context: context(.formal)))
    }

    /// With no shoes at all the closet can make no outfit, and the way forward is adding clothes: no occasion is
    /// tried in place of the one asked for. The same closet with its shoes has them to try.
    @Test func aClosetMissingABasicTriesNoStandIns() {
        let shoeless = everyday.filter { $0.category != .shoes }
        #expect(!Rules.missingBasics(in: shoeless).isEmpty)
        #expect(Rules.occasionGap(in: shoeless, context: context(.formal)) != nil)
        #expect(OutfitGenerator.standIns(in: shoeless, context: context(.formal)).isEmpty)
        #expect(OutfitGenerator.standIns(in: everyday, context: context(.formal)) == Occasion.formal.standIns)
        #expect(generator.suggest(from: shoeless, context: context(.formal)).isEmpty)
    }

    /// No gap, no stand-ins: an occasion the closet can dress on some day but not this one keeps its own result.
    @Test func noGapNoStandIns() {
        #expect(OutfitGenerator.standIns(in: everyday, context: context(.casual)).isEmpty)
    }

    /// The first occasion down the table with an outfit warm enough for the day wins over one before it that has
    /// only outfits too cold: the hoodie is too casual for a date, and only a casual day can wear it.
    @Test func aWarmEnoughStandInWinsOverAColderOneBeforeIt() throws {
        let closet = everyday.filter { $0.category != .outerwear }
        let day = context(.formal)
        let asDate = generator.strictSuggestions(from: closet, context: day.dressed(as: .date))
        try #require(!asDate.isEmpty)
        try #require(asDate.allSatisfy { !$0.isWarmEnough })
        let found = generator.suggest(from: closet, context: day)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.isWarmEnough })
        #expect(found.allSatisfy { $0.standIn == .casual })
    }

    /// With nothing warm enough as any occasion down the table, the warmest of the first that has any, marked too
    /// cold for want of a coat (worked out as that occasion).
    @Test func withNothingWarmEnoughTheWarmestOfTheFirstAreShown() throws {
        let closet = everyday.filter { ![.outerwear, .midLayer].contains($0.category) }
        let found = generator.suggest(from: closet, context: context(.formal, feelsLike: -5))
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.standIn == .date && $0.coldCause == .closet })
    }

    /// Around a piece ("Outfits with this") on an occasion the closet can't dress: the closest outfits with it.
    @Test func aPieceOnAnOccasionTheClosetCantDressGetsStandInsWithIt() throws {
        let shirt = try #require(everyday.first { $0.name == "White oxford shirt" })
        let found = generator.suggest(from: everyday, context: context(.formal), mustInclude: shirt)
        try #require(!found.isEmpty)
        #expect(found.allSatisfy { $0.outfit.contains(shirt) && $0.standIn == .date })
    }

    /// Around a piece on an occasion the closet can dress, nothing changes: what the strict search gives.
    @Test func aPieceOnAnOccasionTheClosetCanDressIsUnchanged() throws {
        let closet = everyday + [OccasionGapTests.oxfords, OccasionGapTests.woolTrousers, OccasionGapTests.blazer]
        let shirt = try #require(closet.first { $0.name == "White oxford shirt" })
        let found = generator.suggest(from: closet, context: context(.formal), mustInclude: shirt)
        try #require(!found.isEmpty)
        #expect(found == generator.strictSuggestions(from: closet, context: context(.formal), mustInclude: shirt))
        #expect(found.allSatisfy { $0.standIn == nil })
        let tee = try #require(closet.first { $0.name == "Navy crew tee" })
        #expect(generator.suggest(from: closet, context: context(.formal), mustInclude: tee).isEmpty)
    }

    /// A stand-in's other clothes are stand-ins too, scored as what it was found as.
    @Test func aStandInsClothesSwapsAreStandIns() throws {
        let (outfit, closet) = try standInWithBelts()
        let asWorn = try context(.formal).dressed(as: #require(outfit.standIn))
        let top = try #require(outfit.outfit.top)
        let versions = generator.swaps(
            replacing: top, in: outfit.outfit, from: closet, context: asWorn, standIn: outfit.standIn
        )
        try #require(!versions.isEmpty)
        #expect(versions.allSatisfy { $0.standIn == outfit.standIn })
        #expect(outfit.wearing(Outfit(items: outfit.outfit.items)).standIn == outfit.standIn)
    }

    /// "Add a belt" to a stand-in that goes without one.
    @Test func anExtraAddedToAStandInIsAStandIn() throws {
        let (outfit, closet) = try standInWithBelts()
        let asWorn = try context(.formal).dressed(as: #require(outfit.standIn))
        let bare = Outfit(items: outfit.outfit.items)
        let versions = generator.additions(
            of: .belt, to: bare, from: closet, context: asWorn, standIn: outfit.standIn
        )
        try #require(!versions.isEmpty)
        #expect(versions.allSatisfy { $0.standIn == outfit.standIn && Self.belt(of: $0.outfit) != nil })
    }

    /// The belt a stand-in wears swapped for the other one, and the stand-in without a belt: both stand-ins.
    @Test func anotherExtraOrNoneOnAStandInIsAStandIn() throws {
        let (outfit, closet) = try standInWithBelts()
        let asWorn = try context(.formal).dressed(as: #require(outfit.standIn))
        let belt = try #require(Self.belt(of: outfit.outfit))
        let versions = generator.swaps(
            replacing: belt, in: outfit.outfit, from: closet, context: asWorn, standIn: outfit.standIn
        )
        let otherBelts = versions.filter { Self.belt(of: $0.outfit) != nil }
        try #require(!otherBelts.isEmpty)
        #expect(otherBelts.allSatisfy { $0.standIn == outfit.standIn && Self.belt(of: $0.outfit) != belt })
        let withoutIt = versions.filter { Self.belt(of: $0.outfit) == nil }
        try #require(withoutIt.count == 1)
        #expect(withoutIt[0].standIn == outfit.standIn)
    }

    /// The first stand-in on a Formal day in the everyday closet with two belts, wearing one of them.
    private func standInWithBelts() throws -> (ScoredOutfit, [Item]) {
        let belts = [("Brown belt", "#6B4A2E"), ("Black belt", "#1C1C1C")].map { name, hex in
            Item(id: name, name: name, category: .belt, colors: [ItemColor(hex: hex)], formality: 3, warmth: 0)
        }
        let closet = everyday + belts
        let found = generator.suggest(from: closet, context: context(.formal))
        let outfit = try #require(found.first { Self.belt(of: $0.outfit) != nil })
        try #require(outfit.standIn != nil)
        return (outfit, closet)
    }

    private static func belt(of outfit: Outfit) -> Item? {
        outfit.extras.first { $0.category == .belt }
    }

    /// The gap comes with the closest outfits, worked out once: what the closet lacks for the occasion asked for.
    /// None when the closet dresses the occasion, nor when it lacks a basic (the way forward is adding clothes).
    @Test func theGapComesWithTheClosestOutfits() throws {
        let day = context(.formal)
        let found = generator.suggestions(from: everyday, context: day)
        try #require(!found.outfits.isEmpty)
        #expect(found.outfits == generator.suggest(from: everyday, context: day))
        let gap = try #require(found.gap)
        #expect(gap == Rules.occasionGap(in: everyday, context: day))

        let dressed = everyday + [OccasionGapTests.oxfords, OccasionGapTests.woolTrousers, OccasionGapTests.blazer]
        #expect(generator.suggestions(from: dressed, context: day).gap == nil)
        let shoeless = everyday.filter { $0.category != .shoes }
        #expect(generator.suggestions(from: shoeless, context: day) == Suggestions(outfits: [], gap: nil))
    }

    /// A stand-in is never said to be dressed right for anything: not the occasion asked for, and not the one it
    /// was found as. An outfit the reasons say is dressed right for its occasion loses that reason as a stand-in.
    @Test func aStandInIsNotSaidToBeDressedRight() throws {
        let isDressCode = { (reason: OutfitReason) -> Bool in
            guard case .dressCode = reason else { return false }
            return true
        }
        let dressedRight = Occasion.allCases.lazy.flatMap { occasion in
            let day = context(occasion)
            return generator.strictSuggestions(from: Fixtures.closet, context: day).lazy
                .filter { OutfitScorer.reasons(for: $0.outfit, context: day).contains(where: isDressCode) }
                .map { (outfit: $0.outfit, day: day) }
        }
        let found = try #require(dressedRight.first)
        #expect(!OutfitScorer.reasons(for: found.outfit, context: found.day, isStandIn: true)
            .contains(where: isDressCode))
    }

    /// Two lists of the same clothes, one found for the occasion and one standing in for another, differ: Today's
    /// list must be seen to change when only that does.
    @Test func aStandInIsNotEqualToTheSameClothesFoundForTheirOwnOccasion() throws {
        let outfit = try #require(generator.suggest(from: everyday, context: context(.formal)).first)
        let own = ScoredOutfit(outfit: outfit.outfit, breakdown: outfit.breakdown, coldCause: outfit.coldCause)
        #expect(outfit != own)
        #expect(outfit == outfit.wearing(outfit.outfit))
    }

    private func context(_ occasion: Occasion, feelsLike: Double = 15) -> OutfitContext {
        OutfitContext(occasion: occasion, weather: Weather(feelsLikeC: feelsLike), date: Fixtures.startDate)
    }
}
