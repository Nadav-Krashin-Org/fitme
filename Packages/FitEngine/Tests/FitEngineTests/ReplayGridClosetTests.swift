import Foundation
import Testing
@testable import FitEngine

/// The replay grid on the engine's two test closets, on every push: what `make closet-replay` runs on a real closet.
struct ReplayGridClosetTests {
    static let fixture = ReplayGrid.run(closet: Fixtures.closet, profile: StyleProfile(), date: Fixtures.startDate)
    static let womens = ReplayGrid.run(
        closet: WomensCloset.items,
        profile: StyleProfile(preferences: StylePreferences(wardrobe: .womenswear)),
        date: Fixtures.startDate
    )

    /// Both closets are dressed on every day of the grid, except where an outfit can't be had for a reason that is
    /// no mistake (`ReplayGrid.Result.unexplainedFindings`). Any other finding is the engine going wrong.
    @Test(arguments: ["fixture", "womens"])
    func nothingLooksWrong(_ name: String) {
        let (closet, result) = name == "fixture" ? (Fixtures.closet, Self.fixture) : (WomensCloset.items, Self.womens)
        for finding in result.unexplainedFindings(in: closet) {
            Issue.record("\(name): \(finding.kind) on \(finding.day): \(finding.pieces) \(finding.why)")
        }
    }

    /// The gate `make test-replay` fails on: a finding planted in a grid that has none unexplained comes back, and
    /// only it.
    @Test func aPlantedFindingIsUnexplained() throws {
        let day = try #require(Self.womens.days.first?.day)
        let planted = ReplayGrid.Finding(kind: .brokenRule, day: day, pieces: ["Black tank top"], why: "Planted.")
        let result = ReplayGrid.Result(
            days: Self.womens.days,
            findings: Self.womens.findings + [planted],
            occasionGaps: Self.womens.occasionGaps
        )
        #expect(result.unexplainedFindings(in: WomensCloset.items) == [planted])
    }

    /// No outfit is explained only by the piece asked for not being worn that day, or the closet lacking the kit
    /// the occasion needs: a casual day, or a cardigan on one, in a closet that can dress both, is a mistake.
    @Test func noOutfitWhereTheClosetCanDressTheDayIsUnexplained() throws {
        let casual = try #require(Self.womens.days.first { $0.day.occasion == .casual && $0.day.piece == nil }?.day)
        let cardigan = try #require(Self.womens.days.first { $0.day.piece?.id == "Grey cardigan" }?.day)
        let planted = [casual, cardigan].map {
            ReplayGrid.Finding(kind: .noOutfit, day: $0, pieces: [], why: "Nothing was offered.")
        }
        let result = ReplayGrid.Result(
            days: Self.womens.days,
            findings: planted,
            occasionGaps: Self.womens.occasionGaps
        )
        #expect(result.unexplainedFindings(in: WomensCloset.items) == planted)
    }

    /// A day the closet can't dress says what it lacks (`Rules.occasionGap`), worked out once for the occasion. A day
    /// it can dress, or one built around a piece, says only that nothing was offered.
    @Test func noOutfitSaysWhatTheClosetLacks() throws {
        let formal = ReplayGrid.Day(occasion: .formal, feelsLikeC: 15, isRainy: false, piece: nil)
        let context = formal.context(profile: StyleProfile(), date: Fixtures.startDate)
        let why = { (gap: OccasionGap?) in
            ReplayGrid.findings(on: formal, offered: [], context: context, closet: [], gap: gap).map(\.why)
        }
        #expect(why(.missing([.bottom, .shoes, .midLayer]))
            == ["Nothing was offered: the closet has no bottoms, shoes or tailored jackets for the occasion."])
        #expect(why(.missing([.bottom], inLaundry: [.shoes, .midLayer]))
            == [
                "Nothing was offered: the closet has no bottoms for the occasion; its shoes and tailored jackets "
                    + "for it are in the laundry.",
            ])
        #expect(why(.missing([], inLaundry: [.shoes]))
            == ["Nothing was offered: the closet's shoes for the occasion are in the laundry."])
        #expect(why(.nothingGoesTogether)
            == ["Nothing was offered: the closet's pieces for the occasion don't make an outfit together."])
        #expect(why(nil) == ["Nothing was offered."])
        let sport = try #require(Self.womens.findings.first { $0.day.occasion == .sport })
        #expect(sport.kind == .closestOutfits)
        #expect(sport.why == "Closest outfits (as Casual): the closet has no tops, bottoms or shoes for the occasion.")
        #expect(Self.womens.occasionGaps == [
            .sport: .missing([.top, .bottom, .shoes]),
            .hike: .missing([.top, .bottom, .shoes]),
        ])
        let blazer = try #require(Self.fixture.findings.first { $0.day.piece != nil })
        #expect(blazer.why == "Nothing was offered.")
    }

    /// A closet with no shoes at all is broken data, not an occasion it can't dress: every day of it is a finding,
    /// Today's as well as "Outfits with this". The check `make test-replay` makes of its own gate relies on it.
    @Test func aClosetWithNoShoesIsAFindingOnEveryDay() {
        let shoeless = WomensCloset.items.filter { $0.category != .shoes }
        let profile = StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
        let result = ReplayGrid.run(closet: shoeless, profile: profile, date: Fixtures.startDate)
        let today = result.unexplainedFindings(in: shoeless).filter { $0.day.piece == nil }
        #expect(today.count == Occasion.allCases.count * ReplayGrid.temperatures.count * 2)
    }

    /// Every Formal day of a closet with no dress trousers, dress shoes or tailored jacket is dressed in the closest
    /// outfits it makes, each row carrying what the closet lacks, and said to be stand-ins in so many words. That
    /// is no mistake: `make test-replay` passes it.
    @Test func formalDaysTheClosetCantDressShowTheClosestOutfits() throws {
        let closet = OccasionGapTests.everyday
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: Fixtures.startDate)
        let rows = result.days.filter { $0.day.occasion == .formal }
        try #require(rows.count == ReplayGrid.temperatures.count * 2)
        let lacking = OccasionGap.missing([.bottom, .shoes, .midLayer])
        for row in rows {
            try #require(!row.outfits.isEmpty, "\(row.day)")
            let standIn = try #require(row.outfits.first?.standIn, "\(row.day)")
            #expect(row.outfits.allSatisfy { $0.standIn == standIn })
            #expect(row.gap == lacking)
            #expect(!row.reasons.contains {
                if case .dressCode = $0 {
                    true
                } else {
                    false
                }
            })
        }
        let entries = result.findings.filter { $0.day.occasion == .formal && $0.kind == .closestOutfits }
        #expect(entries.count == rows.count)
        #expect(entries.allSatisfy {
            $0.why.hasPrefix("Closest outfits (as ")
                && $0.why.hasSuffix("): the closet has no bottoms, shoes or tailored jackets for the occasion.")
        })
        #expect(!result.findings.contains { $0.day.occasion == .formal && $0.kind == .noOutfit })
        #expect(result.occasionGaps[.formal] == lacking)
        #expect(!result.unexplainedFindings(in: closet).contains { $0.day.occasion == .formal })
    }

    /// A stand-in is checked as the occasion it was found as: one that breaks a rule of that occasion is a broken
    /// rule, on a day whose stand-ins are otherwise explained; one that keeps them all isn't, though it's no Formal
    /// outfit.
    @Test func aStandInThatBreaksItsOwnOccasionsRulesIsStillAFinding() throws {
        let closet = OccasionGapTests.everyday
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: Fixtures.startDate)
        let row = try #require(result.days.first { $0.day.occasion == .formal && $0.day.feelsLikeC == 15 })
        let shown = try #require(row.outfits.first)
        let standIn = try #require(shown.standIn)
        let hoodie = try #require(closet.first { $0.name == "Grey zip hoodie" })
        try #require(!Rules.isEligible(hoodie, for: row.context.dressed(as: standIn)))
        let broken = ScoredOutfit(
            outfit: Outfit(items: shown.outfit.items.filter { $0.category != .midLayer } + [hoodie]),
            breakdown: shown.breakdown,
            coldCause: nil,
            standIn: standIn
        )
        let found = ReplayGrid.findings(
            on: row.day, offered: [shown, broken], context: row.context, closet: closet, gap: row.gap
        )
        let brokenRules = found.filter { $0.kind == .brokenRule }
        #expect(brokenRules.map(\.pieces) == [broken.outfit.allItems.map(\.name)])
        let planted = ReplayGrid.Result(days: result.days, findings: found, occasionGaps: result.occasionGaps)
        #expect(planted.unexplainedFindings(in: closet) == brokenRules)
    }

    /// "Outfits with this" on a Formal day the closet can't dress, which the grid itself doesn't search: the closest
    /// outfits with the piece, explained by what the closet lacks, and not without it.
    @Test func aPieceOnAFormalDayTheClosetCantDressGetsExplainedStandIns() throws {
        let closet = OccasionGapTests.everyday
        let shirt = try #require(closet.first { $0.name == "White oxford shirt" })
        let day = ReplayGrid.Day(occasion: .formal, feelsLikeC: 15, isRainy: false, piece: shirt)
        let context = day.context(profile: StyleProfile(), date: Fixtures.startDate)
        let outfits = OutfitGenerator().suggest(from: closet, context: context, mustInclude: shirt)
        try #require(!outfits.isEmpty)
        #expect(outfits.allSatisfy { $0.standIn != nil && $0.outfit.contains(shirt) })
        let gap = Rules.occasionGap(in: closet, context: context)
        try #require(gap != nil)
        let found = ReplayGrid.findings(on: day, offered: outfits, context: context, closet: closet, gap: gap)
        try #require(found.contains { $0.kind == .closestOutfits })
        let row = ReplayGrid.DayResult(day: day, context: context, outfits: outfits, reasons: [], gap: gap)
        let explained = try ReplayGrid.Result(days: [row], findings: found, occasionGaps: [.formal: #require(gap)])
        #expect(explained.unexplainedFindings(in: closet).isEmpty)
        let unexplained = ReplayGrid.Result(days: [row], findings: found, occasionGaps: [:])
        #expect(unexplained.unexplainedFindings(in: closet).map(\.kind) == [.closestOutfits])
    }

    /// The gate reads the gap the grid worked out, not the finding's words.
    @Test func theGateReadsTheGapNotTheWords() throws {
        let closet = OccasionGapTests.everyday
        let result = ReplayGrid.run(closet: closet, profile: StyleProfile(), date: Fixtures.startDate)
        let formal = try #require(result.days.first { $0.day.occasion == .formal }?.day)
        let planted = ReplayGrid.Finding(kind: .noOutfit, day: formal, pieces: [], why: "Nothing was offered.")
        let replanted = ReplayGrid.Result(days: result.days, findings: [planted], occasionGaps: result.occasionGaps)
        #expect(replanted.unexplainedFindings(in: closet).isEmpty)
    }

    /// A Formal day left empty in a closet that can dress it is the engine going wrong, whatever its text says.
    @Test func anEmptyFormalDayTheClosetCanDressIsUnexplained() throws {
        let formal = try #require(Self.womens.days.first { $0.day.occasion == .formal }?.day)
        let planted = ReplayGrid.Finding(kind: .noOutfit, day: formal, pieces: [], why: "Nothing was offered.")
        let result = ReplayGrid.Result(
            days: Self.womens.days,
            findings: [planted],
            occasionGaps: Self.womens.occasionGaps
        )
        #expect(result.unexplainedFindings(in: WomensCloset.items) == [planted])
    }

    /// The women's closet is dressed in its dresses and its skirts, not only in trousers.
    @Test func dressesAndSkirtsAreWorn() {
        let worn = Self.womens.days.flatMap(\.outfits).map(\.outfit)
        #expect(worn.contains { $0.onePiece != nil })
        #expect(worn.contains { $0.bottom?.isSkirt == true })
    }

    /// Every occasion at every temperature, dry then wet; then each mid layer and jacket of the fixture closet, by
    /// id, at 3° and 9° on a dry casual day. Written out here rather than read from the grid's own constants.
    @Test func everyDayOfTheGridIsSearched() {
        let occasions: [Occasion] = [.casual, .smartCasual, .work, .date, .formal, .sport, .hike, .beach, .travel]
        let today: [String] = occasions.flatMap { occasion in
            [3.0, 9, 15, 18, 25, 32].flatMap { (feelsLike: Double) -> [String] in
                [false, true].map { "\(occasion.rawValue) \(feelsLike) \($0 ? "rain" : "dry") -" }
            }
        }
        let layers = ["m01", "m02", "m03", "m04", "m05", "m06", "o01", "o02", "o03", "o04", "o05", "o06", "o07"]
        let withThis: [String] = layers.flatMap { id in [3.0, 9].map { "casual \($0) dry \(id)" } }
        let searched = Self.fixture.days.map(\.day).map {
            "\($0.occasion.rawValue) \($0.feelsLikeC) \($0.isRainy ? "rain" : "dry") \($0.piece?.id ?? "-")"
        }
        #expect(searched == today + withThis)
    }

    /// What the grid finds, for reading rather than checking. Run with
    /// `PRINT_REPLAY_GRID=1 swift test --filter ReplayGridClosetTests` in `Packages/FitEngine`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PRINT_REPLAY_GRID"] != nil))
    func printTheFindings() {
        for (name, result) in [("fixture", Self.fixture), ("womens", Self.womens)] {
            print("\n\(name): \(result.days.count) days, \(result.findings.count) findings")
            for finding in result.findings {
                let day = finding.day
                let piece = day.piece.map { "with \($0.name), " } ?? ""
                print(
                    "  \(finding.kind) \(piece)\(day.occasion.rawValue) \(Int(day.feelsLikeC))°"
                        + "\(day.isRainy ? " rain" : ""): \(finding.pieces.joined(separator: " + ")) | \(finding.why)"
                )
            }
        }
    }
}
