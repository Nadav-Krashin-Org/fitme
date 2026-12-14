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
    /// no mistake: a run or a hike in a closet with no sportswear or outdoor gear, or "Outfits with this" for a piece
    /// that isn't worn on the day (a formal blazer on a casual one). Any other finding is the engine going wrong.
    @Test(arguments: ["fixture", "womens"])
    func nothingLooksWrong(_ name: String) {
        let (closet, result) = name == "fixture" ? (Fixtures.closet, Self.fixture) : (WomensCloset.items, Self.womens)
        for finding in result.findings {
            let day = finding.day
            let searched = result.days.first { $0.day == day }
            let explained = switch finding.kind {
            case .noOutfit:
                if let piece = day.piece, let context = searched?.context {
                    !Rules.isEligible(piece, for: context)
                } else {
                    !day.occasion.requiredStyles.isEmpty && Self.lacksKit(closet, for: day.occasion)
                }
            default:
                false
            }
            #expect(explained, "\(name): \(finding.kind) on \(day): \(finding.pieces) \(finding.why)")
        }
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
            [3.0, 9, 18, 25, 32].flatMap { (feelsLike: Double) -> [String] in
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

    /// No top, bottom, one-piece or pair of shoes with the styles the occasion needs.
    private static func lacksKit(_ closet: [Item], for occasion: Occasion) -> Bool {
        let needed: Set<ItemCategory> = [.top, .bottom, .onePiece, .shoes]
        return !closet.contains {
            needed.contains($0.category) && !$0.styleTags.isDisjoint(with: occasion.requiredStyles)
        }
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
