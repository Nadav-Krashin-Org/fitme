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
        let result = ReplayGrid.Result(days: Self.womens.days, findings: Self.womens.findings + [planted])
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
        let result = ReplayGrid.Result(days: Self.womens.days, findings: planted)
        #expect(result.unexplainedFindings(in: WomensCloset.items) == planted)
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
