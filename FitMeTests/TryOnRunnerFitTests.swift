import Foundation
import Testing

/// A piece in the try-on runner's set file may give its fit, as the app sends it (`scripts/tryon-runner`, compiled
/// into these tests). A fit the proxy would refuse is refused before anything is prepared or sent.
struct TryOnRunnerFitTests {
    private let folder: URL

    init() throws {
        folder = try TryOnFixtures.folder()
    }

    private func plan(_ outfits: String) throws -> TryOnPlan {
        let file = folder.appending(path: "set.json")
        let text = #"{ "people": [{ "id": "A", "photo": "/photos/a.jpg" }], "outfits": "# + outfits
            + #", "runs": [["A", "o01"]] }"#
        try Data(text.utf8).write(to: file)
        return try TryOnPlan.load(TryOnRunnerOptions.parse(
            ["--set", file.path, "--out", folder.appending(path: "out").path]
        ))
    }

    @Test func aPieceMayGiveItsFit() throws {
        let plan = try plan(
            #"[{ "id": "o01", "pieces": [{ "image": "/t.png", "role": "top", "fit": "oversized" }, "#
                + #"{ "image": "/j.png", "role": "bottom" }] }]"#
        )

        #expect(plan.runs[0].outfit.pieces == [
            TryOnSet.Piece(image: "/t.png", role: "top", fit: "oversized"),
            TryOnSet.Piece(image: "/j.png", role: "bottom"),
        ])
    }

    @Test(arguments: [
        (#"{ "image": "/t.png", "role": "top", "fit": "baggy" }"#, #"o01: no fit "baggy""#),
        (#"{ "image": "/t.png", "role": "top", "fit": "Oversized" }"#, #"o01: no fit "Oversized""#),
        (#"{ "image": "/s.png", "role": "shoes", "fit": "slim" }"#, "o01: a fit is only for clothes, not the shoes"),
        (#"{ "image": "/b.png", "role": "bag", "fit": "regular" }"#, "o01: a fit is only for clothes, not the bag"),
    ])
    func aFitTheProxyWouldRefuseIsRefused(piece: String, problem: String) {
        #expect(throws: TryOnRunnerError.invalidSet(problem)) {
            try plan(#"[{ "id": "o01", "pieces": ["# + piece + "] }]")
        }
    }
}
