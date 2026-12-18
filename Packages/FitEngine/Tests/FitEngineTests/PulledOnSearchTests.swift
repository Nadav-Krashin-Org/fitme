import Foundation
import Testing
@testable import FitEngine

/// Where a tee under a pulled-on long sleeve belongs: casual, travel and date days. An open shirt also goes to
/// smart casual and the beach.
struct PulledOnOccasionTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    let closet = [
        Pulled.navyHenley, Worn.whiteTee, Worn.chambray, Worn.chinos, Worn.sneakers, Worn.loafers,
    ]

    private func found(_ occasion: Occasion) -> Set<String> {
        Set(OutfitGenerator().allOutfits(from: closet, context: Worn.day(occasion, 15)).map(\.outfit.topsAsWorn))
    }

    @Test(arguments: [Occasion.casual, .travel, .date])
    func itIsForCasualTravelAndDateDays(occasion: Occasion) {
        let day = Worn.day(occasion, 15)
        #expect(!Rules.violations(of: Pulled.pair, context: day).contains(.occasionMismatch))
        #expect(Layering.suits(outer: Pulled.navyHenley, inner: Worn.whiteTee, context: day))
        #expect(found(occasion).contains("Navy henley over White tee"))
    }

    @Test(arguments: [Occasion.smartCasual, .beach, .work, .formal, .sport, .hike])
    func itIsNotForOtherDays(occasion: Occasion) {
        let day = Worn.day(occasion, 15)
        #expect(Rules.violations(of: Pulled.pair, context: day).contains(.occasionMismatch))
        #expect(!Layering.suits(outer: Pulled.navyHenley, inner: Worn.whiteTee, context: day))
        #expect(!found(occasion).contains("Navy henley over White tee"))
    }

    /// The same days and closet still offer the open shirt over the tee where it belongs.
    @Test(arguments: [Occasion.smartCasual, .beach])
    func theOpenShirtStillGoesToSmartCasualAndTheBeach(occasion: Occasion) {
        let day = Worn.day(occasion, 15)
        let open = Outfit(items: [Worn.chambray, Worn.whiteTee, Worn.chinos, Worn.sneakers])
        #expect(!Rules.violations(of: open, context: day).contains(.occasionMismatch))
        #expect(Layering.suits(outer: Worn.chambray, inner: Worn.whiteTee, context: day))
        #expect(found(occasion).contains("Chambray shirt over White tee"))
    }
}

/// The days a tee under a pulled-on long sleeve is offered on, around either top, and what a swap of either gives.
struct PulledOnGeneratorTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset
    let generator = OutfitGenerator()
    let closet = [
        Pulled.navyHenley, Pulled.blackLongTee, Worn.whiteTee, Pulled.creamTee, Worn.navyTee, Worn.blueOxford,
        Worn.chinos, Worn.sneakers,
    ]

    private func worn(_ closet: [Item], _ context: OutfitContext, with piece: Item? = nil) -> Set<String> {
        Set(generator.suggest(from: closet, context: context, limit: 30, mustInclude: piece).map(\.outfit.topsAsWorn))
    }

    @Test func aTeeUnderTheHenleyIsOfferedOnACoolCasualDay() {
        let basics = [Pulled.navyHenley, Worn.whiteTee, Worn.chinos, Worn.sneakers]
        let cool = Worn.day(.casual, 15)
        let offered = generator.suggest(from: basics, context: cool)
        #expect(offered.map(\.outfit.topsAsWorn) == ["Navy henley over White tee"])
        #expect(offered.allSatisfy { $0.isWarmEnough && Rules.isValid($0.outfit, context: cool) })
        // On a mild or warm day each is worn alone.
        #expect(worn(basics, Worn.day(.casual, 20)) == ["Navy henley", "White tee"])
        #expect(worn(basics, Worn.day(.casual, 25)) == ["Navy henley", "White tee"])
    }

    @Test func outfitsWithThisFindThePairFromEitherTop() {
        let cool = Worn.day(.casual, 15)
        // And one tee over the henley, since a short sleeve over a long one became an outfit: the navy one, which
        // has nothing to show against. The white and the cream tee are under the henley already, and a list
        // shows two tops one way round only.
        #expect(worn(closet, cool, with: Pulled.navyHenley) == [
            "Navy henley over White tee", "Navy henley over Cream tee", "Navy tee over Navy henley",
        ])
        #expect(worn(closet, cool, with: Worn.whiteTee) == [
            "Navy henley over White tee", "Black long-sleeve tee over White tee", "Blue oxford shirt over White tee",
        ])
        // The navy tee doesn't show under the navy henley or the black long sleeve: it goes under the open oxford,
        // and (since a short sleeve over a long one became an outfit) over a long sleeve, once in the list.
        #expect(worn(closet, cool, with: Worn.navyTee) == [
            "Blue oxford shirt over Navy tee",
            "Navy tee over Navy henley",
        ])
        // Asked for trousers, both kinds are found.
        let withChinos = worn(closet, cool, with: Worn.chinos)
        #expect(withChinos.contains("Navy henley over White tee"))
        #expect(withChinos.contains { $0.hasPrefix("Blue oxford shirt over ") })
    }

    /// A top the pool doesn't hold ("Before you buy") takes either role. The same two tops are found the other way
    /// round too, since a short sleeve over a long one became an outfit: every outfit there is, not a list shown.
    @Test func aTopFromOutsideThePoolIsTriedOverAndUnder() {
        let cool = Worn.day(.casual, 15)
        let bothWays: Set = ["Navy henley over White tee", "White tee over Navy henley"]
        let withoutHenley = [Worn.whiteTee, Worn.chinos, Worn.sneakers]
        let over = generator.build(from: withoutHenley, context: cool, mustInclude: Pulled.navyHenley, beam: 60)
        #expect(Set(over.map(\.outfit.topsAsWorn)) == bothWays)
        let withoutTee = [Pulled.navyHenley, Worn.chinos, Worn.sneakers]
        let under = generator.allOutfits(from: withoutTee, context: cool, mustInclude: Worn.whiteTee)
        #expect(Set(under.map(\.outfit.topsAsWorn)) == bothWays)
    }

    @Test func swappingTheHenleyPutsAnotherTopOverTheSameTee() {
        let swaps = generator.swaps(
            replacing: Pulled.navyHenley, in: Pulled.pair, from: closet, context: Worn.day(.casual, 15)
        )
        // Another long sleeve pulled on, or a shirt worn open. The tee alone is too cold for 15°.
        #expect(Set(swaps.map(\.outfit.topsAsWorn)) == [
            "Black long-sleeve tee over White tee", "Blue oxford shirt over White tee",
        ])
        #expect(swaps.allSatisfy { $0.outfit.bottom == Worn.chinos && $0.outfit.shoes == Worn.sneakers })
    }

    @Test func swappingTheTeePutsAnotherUnderTheHenley() {
        let swaps = generator.swaps(
            replacing: Worn.whiteTee, in: Pulled.pair, from: closet, context: Worn.day(.casual, 15)
        )
        // Not the navy tee, which wouldn't show, and not the henley alone, which is too cold for 15°.
        #expect(swaps.map(\.outfit.topsAsWorn) == ["Navy henley over Cream tee"])
    }

    /// Under a jacket at 8° the pair is worn; without the tee the henley and jacket are still warm enough, so
    /// going without is offered. The tee alone under the jacket isn't.
    @Test func eitherTopCanComeOffWhenTheRestStillWorks() {
        let cold = Worn.day(.casual, 8)
        let worn = Outfit(items: Pulled.pair.items + [Worn.jacket])
        #expect(Rules.isValid(worn, context: cold))
        let withoutTee = generator.swaps(replacing: Worn.whiteTee, in: worn, from: closet, context: cold)
        #expect(Set(withoutTee.map(\.outfit.topsAsWorn)) == ["Navy henley over Cream tee", "Navy henley"])
        let withoutHenley = generator.swaps(replacing: Pulled.navyHenley, in: worn, from: closet, context: cold)
        #expect(Set(withoutHenley.map(\.outfit.topsAsWorn)) == [
            "Black long-sleeve tee over White tee", "Blue oxford shirt over White tee",
        ])
    }

    @Test func thePairIsSaidInTheReasonsWithItsKind() {
        let said = OutfitReason.layeredTops(inner: Worn.whiteTee, outer: Pulled.navyHenley, kind: .pulledOn)
        #expect(OutfitScorer.reasons(for: Pulled.pair, context: Worn.day(.casual, 15)).first == said)
        #expect(OutfitScorer.reasons(for: Pulled.pair, context: nil).first == said)
    }
}

/// Outfits with one top are found and scored as before there were pulled-on pairs: the pair search has a budget of
/// its own. Shown by taking the words "henley" and "long-sleeve tee" out of the closet's names, which leaves the
/// same pieces with no pulled-on pair among them.
struct OneTopStabilityTests {
    typealias Worn = LayeredCloset
    typealias Pulled = PulledOnCloset

    static let closet = Fixtures.closet + [
        Pulled.navyHenley, Pulled.blackLongTee, Pulled.creamTee, Pulled.lightJacket,
    ]

    /// The same pieces, ids and tags, with no word a pulled-on pair is read from.
    static let withoutTheWords: [Item] = closet.map { item in
        var renamed = item
        renamed.name = item.name
            .replacingOccurrences(of: "long-sleeve tee", with: "top")
            .replacingOccurrences(of: "henley", with: "top")
        return renamed
    }

    static let days: [(Occasion, Double)] = [(.casual, 8), (.casual, 15), (.casual, 18), (.travel, 12), (.date, 15)]

    /// One-top candidates on the fixture closet as the code before pulled-on pairs found them (commit c2a8451, run
    /// from a copy of it): how many, a hash of their ids and scores in order (`OutfitGenerator.tieBreakKey`), and
    /// the first of them.
    ///
    /// Pinned again on 2026-12-18, when a piece too light for its warm coat stopped being an outfit (a tee under the
    /// puffer, an oxford under the overcoat): the counts on the cool days fell, from 295, 357, 311 and 175. Run with
    /// that rule switched off, the old counts and hashes came back exactly, and the new lists are the old ones with
    /// those outfits taken out, in the same order at the same scores.
    struct Before {
        let occasion: Occasion
        let feelsLike: Double
        let count: Int
        let hash: UInt64
        let first: String

        init(_ occasion: Occasion, _ feelsLike: Double, _ count: Int, _ hash: UInt64, _ first: String) {
            (self.occasion, self.feelsLike, self.count, self.hash, self.first) = (
                occasion, feelsLike, count, hash, first
            )
        }
    }

    static let before = [
        Before(.casual, 8, 246, 17_622_236_099_815_846_222, "o01+m01+t07+b02+s01 98.02919708029196"),
        Before(.casual, 12, 308, 1_706_182_785_117_401_778, "o01+t17+b01+s01 99.12408759124088"),
        Before(.casual, 18, 186, 6_819_819_440_013_640_819, "o01+t05+b02+s01 100.0"),
        Before(.casual, 20, 197, 13_771_500_494_236_531_379, "o01+t05+b02+s01 100.0"),
        Before(.travel, 15, 260, 13_046_320_016_355_634_672, "o01+t17+b01+s01 99.12408759124088"),
        Before(.date, 15, 151, 11_407_991_624_408_343_160, "m03+t11+b13+s02 98.68613138686133"),
    ]

    /// The fixture closet has a thin henley and plain tees, so pulled-on pairs are found on these days; the
    /// outfits with one top are the ones found before, in the same order, at the same scores.
    @Test func oneTopCandidatesAreWhatTheyWereBeforePulledOnPairs() {
        var pulledOn = 0
        for day in Self.before {
            let found = candidates(Fixtures.closet, day.occasion, day.feelsLike)
            pulledOn += found.count { $0.outfit.layering == .pulledOn }
            let lines = found.filter { $0.outfit.innerTop == nil }.map { "\($0.id) \($0.score)" }
            #expect(lines.count == day.count, "\(day.occasion) \(day.feelsLike)°")
            #expect(lines.first == day.first, "\(day.occasion) \(day.feelsLike)°")
            #expect(
                OutfitGenerator.tieBreakKey(lines.joined(separator: "\n"), day: 0) == day.hash,
                "\(day.occasion) \(day.feelsLike)°"
            )
        }
        #expect(pulledOn > 0)
    }

    /// The open shirt over a tee keeps its own budget, so its outfits are also the ones found without any
    /// pulled-on pair in the closet.
    @Test func openShirtCandidatesAndTheirScoresAreTheSame() {
        for (occasion, feelsLike) in Self.days + [(.casual, 20), (.casual, 12)] {
            let open = { (found: [ScoredOutfit]) in
                found.filter { $0.outfit.layering == .openShirt }.map { "\($0.id) \($0.score)" }
            }
            let real = open(candidates(Self.closet, occasion, feelsLike))
            let plain = open(candidates(Self.withoutTheWords, occasion, feelsLike))
            #expect(!real.isEmpty, "\(occasion) \(feelsLike)°")
            #expect(real == plain, "\(occasion) \(feelsLike)°")
        }
    }

    private func candidates(_ closet: [Item], _ occasion: Occasion, _ feelsLike: Double) -> [ScoredOutfit] {
        OutfitGenerator().build(
            from: closet, context: Fixtures.context(occasion, Weather(feelsLikeC: feelsLike)), mustInclude: nil,
            beam: 60
        )
    }

    @Test func theRenamedClosetHasNoPulledOnPair() {
        for (occasion, feelsLike) in Self.days {
            let plain = candidates(Self.withoutTheWords, occasion, feelsLike)
            #expect(plain.allSatisfy { $0.outfit.layering != .pulledOn })
        }
        // And the real one has, or the comparison below would compare nothing.
        #expect(candidates(Self.closet, .casual, 15).contains { $0.outfit.layering == .pulledOn })
    }

    @Test func oneTopCandidatesAndTheirScoresAreTheSame() {
        for (occasion, feelsLike) in Self.days {
            let oneTop = { (found: [ScoredOutfit]) in
                found.filter { $0.outfit.innerTop == nil }.map { "\($0.id) \($0.score)" }
            }
            let real = oneTop(candidates(Self.closet, occasion, feelsLike))
            let plain = oneTop(candidates(Self.withoutTheWords, occasion, feelsLike))
            #expect(!real.isEmpty, "\(occasion) \(feelsLike)°")
            #expect(real == plain, "\(occasion) \(feelsLike)°")
        }
    }

    /// The list shown is picked from all the candidates, so a pulled-on pair can take a place in it. On a day no
    /// such pair suits, the list is the same; on a day one does, every one-top outfit shown is one the search
    /// found before, at the same score.
    @Test func theListShownChangesOnlyWhereAPairSuits() {
        let generator = OutfitGenerator()
        for (occasion, feelsLike) in [(Occasion.casual, 20.0), (.casual, 24), (.smartCasual, 15), (.work, 15)] {
            let context = Fixtures.context(occasion, Weather(feelsLikeC: feelsLike))
            let real = generator.suggest(from: Self.closet, context: context).map(\.id)
            let plain = generator.suggest(from: Self.withoutTheWords, context: context).map(\.id)
            #expect(!real.isEmpty, "\(occasion) \(feelsLike)°")
            #expect(real == plain, "\(occasion) \(feelsLike)°")
        }
        for (occasion, feelsLike) in Self.days {
            let context = Fixtures.context(occasion, Weather(feelsLikeC: feelsLike))
            let before = Dictionary(
                uniqueKeysWithValues: candidates(Self.withoutTheWords, occasion, feelsLike).map { ($0.id, $0.score) }
            )
            let shown = generator.suggest(from: Self.closet, context: context, limit: 10)
            for outfit in shown where outfit.outfit.innerTop == nil {
                #expect(before[outfit.id] == outfit.score, "\(occasion) \(feelsLike)°: \(outfit.id)")
            }
        }
    }
}
