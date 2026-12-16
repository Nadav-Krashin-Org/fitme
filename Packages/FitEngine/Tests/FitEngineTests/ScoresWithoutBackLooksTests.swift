import Foundation
import Testing
@testable import FitEngine

/// The two test closets have no back looks, so counting a piece's back must leave them dressed exactly as before:
/// the same outfits in the same order with the same scores, on every day of the replay grid. The lists in
/// `Fixtures/scores-without-back-looks-*.txt` were recorded on the commit before backs counted.
///
/// A change that is meant to move scores records them again, and says so in its commit:
/// `FITME_RECORD_SCORES=1 swift test --filter ScoresWithoutBackLooksTests`.
struct ScoresWithoutBackLooksTests {
    /// The app's demo closet, read from the checkout as the closet replay reads it.
    static let demoCloset: [Item] = {
        let checkout = URL(filePath: #filePath).appending(path: "../../../../..").standardizedFileURL
        let file = checkout.appending(path: "FitMe/DemoData/DemoCloset.json")
        return try! JSONDecoder().decode([Item].self, from: Data(contentsOf: file))
    }()

    @Test(arguments: ["demo", "womens"])
    func aClosetWithNoBackLooksIsDressedAsBefore(_ name: String) throws {
        let (closet, profile) = name == "demo" ? (Self.demoCloset, StyleProfile())
            : (WomensCloset.items, StyleProfile(preferences: StylePreferences(wardrobe: .womenswear)))
        let result = ReplayGrid.run(closet: closet, profile: profile, date: Fixtures.startDate)
        let lines = result.days.map(Self.line)
        let fixture = "scores-without-back-looks-\(name)"
        if ProcessInfo.processInfo.environment["FITME_RECORD_SCORES"] == "1" {
            let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures")
            try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: folder.appending(path: "\(fixture).txt"))
            return
        }
        let url = try #require(Bundle.module.url(forResource: fixture, withExtension: "txt"))
        let recorded = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
        #expect(lines.count == recorded.count)
        for (now, before) in zip(lines, recorded) where now != before {
            Issue.record("""
            The \(name) closet has no back looks and must score as it did before backs counted.
              before: \(before)
              now:    \(now)
            If scores were meant to move, record them again and say so in the commit:
            FITME_RECORD_SCORES=1 swift test --filter ScoresWithoutBackLooksTests
            """)
        }
    }

    /// One search of the grid: the day, then each outfit shown, in order, with its extras, its score and a digest of
    /// every number of its breakdown.
    private static func line(_ result: ReplayGrid.DayResult) -> String {
        let day = result.day
        let asked = day.piece.map { " with \($0.id)" } ?? ""
        let outfits = result.outfits.map { scored in
            let standIn = scored.standIn.map { " as \($0)" } ?? ""
            let cold = scored.isWarmEnough ? "" : " cold"
            return "\(scored.outfit.compositionID)\(standIn)\(cold) \(scored.score) \(digest("\(scored.breakdown)"))"
        }
        let weather = "\(Int(day.feelsLikeC))° \(day.isRainy ? "rain" : "dry")"
        return "\(day.occasion) \(weather)\(asked): " + (outfits.isEmpty ? "nothing" : outfits.joined(separator: " | "))
    }

    /// FNV-1a, the same on every run and machine, unlike `Hasher`. `text` holds each number at full precision.
    private static func digest(_ text: String) -> String {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in text.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        return String(hash, radix: 16)
    }
}
