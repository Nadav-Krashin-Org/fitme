import CoreGraphics
import Foundation
import Testing
import UIKit

/// The try-on runner's own rules (`scripts/tryon-runner`, compiled into these tests): what it refuses before
/// anything is prepared or sent, and how its background score is counted. Nothing here reaches a network.
struct TryOnRunnerTests {
    private let folder: URL

    init() throws {
        folder = try TryOnFixtures.folder()
    }

    private let json = """
    { "people": [{ "id": "A", "photo": "/photos/a.jpg" }, { "id": "B", "photo": "/photos/b.jpg" }],
      "outfits": [{ "id": "o01", "pieces": [{ "image": "/pieces/tee.png", "role": "top" },
                                            { "image": "/pieces/jeans.png", "role": "bottom" }] }],
      "runs": [["A", "o01"], ["B", "o01"]] }
    """

    private func setFile(_ text: String? = nil, in place: URL? = nil) throws -> URL {
        let file = (place ?? folder).appending(path: "set.json")
        try Data((text ?? json).utf8).write(to: file)
        return file
    }

    private func options(set: URL, out: URL? = nil, _ rest: String...) throws -> TryOnRunnerOptions {
        try TryOnRunnerOptions.parse(
            ["--set", set.path, "--out", (out ?? folder.appending(path: "out")).path] + rest
        )
    }

    // MARK: The command line

    @Test func theOptionsAreRead() throws {
        let parsed = try TryOnRunnerOptions.parse(["--set", "/s/set.json", "--out", "/o", "--live", "--max", "3"])

        #expect(parsed == TryOnRunnerOptions(
            set: URL(fileURLWithPath: "/s/set.json"),
            out: URL(fileURLWithPath: "/o"),
            live: true,
            max: 3
        ))
        let dry = try TryOnRunnerOptions.parse(["--set", "/s/set.json", "--out", "/o"])
        #expect(!dry.live)
        #expect(dry.max == nil)
    }

    @Test(arguments: [
        (["--out", "/o"], "--set is required"),
        (["--set", "/s.json"], "--out is required"),
        (["--set", "/s.json", "--out", "/o", "--live"], "--live needs --max <n>"),
        (["--set", "/s.json", "--out", "/o", "--live", "--max", "0"], "--max must be a number above zero"),
        (["--set", "/s.json", "--out", "/o", "--max", "many"], "--max must be a number above zero"),
        (["--set", "/s.json", "--out"], "--out needs a value"),
        (["--set", "/s.json", "--out", "/o", "--send"], "unknown argument --send"),
    ])
    func aWrongCommandLineIsRefused(arguments: [String], problem: String) {
        #expect(throws: TryOnRunnerError.usage(problem)) { try TryOnRunnerOptions.parse(arguments) }
    }

    // MARK: The set file

    @Test func theSetFileIsReadIntoRuns() throws {
        let plan = try TryOnPlan.load(options(set: setFile(), "--live", "--max", "2"))

        #expect(plan.sends)
        #expect(plan.runs.map(\.person.id) == ["A", "B"])
        #expect(plan.runs.map(\.person.photo) == ["/photos/a.jpg", "/photos/b.jpg"])
        #expect(plan.runs.map(\.outfit.id) == ["o01", "o01"])
        #expect(plan.runs[0].outfit.pieces == [
            TryOnSet.Piece(image: "/pieces/tee.png", role: "top"),
            TryOnSet.Piece(image: "/pieces/jeans.png", role: "bottom"),
        ])
    }

    @Test func moreRunsThanMaxIsRefused() throws {
        let set = try setFile()

        #expect(throws: TryOnRunnerError.tooManyRuns(runs: 2, max: 1)) {
            try TryOnPlan.load(options(set: set, "--live", "--max", "1"))
        }
        #expect(throws: TryOnRunnerError.tooManyRuns(runs: 2, max: 1)) {
            try TryOnPlan.load(options(set: set, "--max", "1"))
        }
    }

    @Test func aSetFileOrAnOutputFolderInsideAGitCheckoutIsRefused() throws {
        let checkout = folder.appending(path: "some-repo")
        try FileManager.default.createDirectory(
            at: checkout.appending(path: ".git"),
            withIntermediateDirectories: true
        )
        let deep = checkout.appending(path: "private/sets")
        try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
        let inside = try setFile(in: deep)
        let outside = try setFile()
        let repository = CheckoutGuard.resolved(checkout).path

        #expect(throws: TryOnRunnerError.insideGitCheckout(
            CheckoutGuard.resolved(inside).path,
            repository: repository
        )) {
            try TryOnPlan.load(options(set: inside))
        }
        let out = checkout.appending(path: "out/not-made-yet")
        #expect(throws: TryOnRunnerError.insideGitCheckout(CheckoutGuard.resolved(out).path, repository: repository)) {
            try TryOnPlan.load(options(set: outside, out: out))
        }
        // FitMe's own checkout is one of them.
        let own = CheckoutGuard.checkout.appending(path: "tryon-out")
        #expect(throws: TryOnRunnerError.insideGitCheckout(
            own.path,
            repository: CheckoutGuard.checkout.path
        )) {
            try TryOnPlan.load(options(set: outside, out: own))
        }
    }

    @Test(arguments: [
        (#"{ "people": [], "outfits": [], "runs": [["A", "o01"]] }"#, "no person A"),
        (
            #"{ "people": [{ "id": "A", "photo": "/a.jpg" }], "outfits": [], "runs": [["A", "o09"]] }"#,
            "no outfit o09"
        ),
        (#"{ "people": [], "outfits": [], "runs": [["A"]] }"#, "a run is [person, outfit]"),
        (
            #"{ "people": [], "outfits": [{ "id": "o02", "pieces": [] }], "runs": [] }"#,
            "outfit o02 has no pieces"
        ),
        (
            #"{ "people": [{ "id": "A", "photo": "a.jpg" }], "outfits": [], "runs": [] }"#,
            "a.jpg isn't an absolute path"
        ),
        (
            #"{ "people": [{ "id": "../A", "photo": "/a.jpg" }], "outfits": [], "runs": [] }"#,
            "ids are letters, digits, - and _ only"
        ),
        (
            #"{ "people": [{ "id": "A", "photo": "/a.jpg" }, { "id": "A", "photo": "/b.jpg" }], "#
                + #""outfits": [], "runs": [] }"#,
            "two people share an id"
        ),
    ])
    func aWrongSetIsRefused(text: String, problem: String) throws {
        let set = try setFile(text)
        #expect(throws: TryOnRunnerError.invalidSet(problem)) { try TryOnPlan.load(options(set: set)) }
    }

    /// A photo of a person inside a git checkout is refused like the set file that names it.
    @Test func aPersonsPhotoInsideAGitCheckoutIsRefused() throws {
        let checkout = folder.appending(path: "photos-repo")
        try FileManager.default.createDirectory(at: checkout.appending(path: ".git"), withIntermediateDirectories: true)
        let photo = CheckoutGuard.resolved(checkout.appending(path: "me/a.jpg")).path
        let set = try setFile(#"{ "people": [{ "id": "A", "photo": "\#(photo)" }], "outfits": [], "runs": [] }"#)

        #expect(throws: TryOnRunnerError.insideGitCheckout(
            photo,
            repository: CheckoutGuard.resolved(checkout).path
        )) {
            try TryOnPlan.load(options(set: set))
        }
    }

    // MARK: The output folder

    @Test func outputIsWrittenOnlyInsideTheOutputFolder() throws {
        let out = folder.appending(path: "out")
        let elsewhere = folder.appending(path: "elsewhere")
        for made in [out, elsewhere] {
            try FileManager.default.createDirectory(at: made, withIntermediateDirectories: true)
        }
        #expect(try TryOnOutput.file("01-A-o01.jpg", in: out) == out.appending(path: "01-A-o01.jpg"))

        // A link left in the folder under a name the runner writes.
        try FileManager.default.createSymbolicLink(
            at: out.appending(path: "results.jsonl"),
            withDestinationURL: elsewhere.appending(path: "taken.jsonl")
        )
        #expect(throws: TryOnRunnerError.outsideOutput("results.jsonl")) {
            try TryOnOutput.file("results.jsonl", in: out)
        }
        // And a link to a file that is there.
        try Data().write(to: elsewhere.appending(path: "there.txt"))
        try FileManager.default.createSymbolicLink(
            at: out.appending(path: "summary.txt"),
            withDestinationURL: elsewhere.appending(path: "there.txt")
        )
        #expect(throws: TryOnRunnerError.outsideOutput("summary.txt")) {
            try TryOnOutput.file("summary.txt", in: out)
        }
        #expect(throws: TryOnRunnerError.outsideOutput("../elsewhere/a.jpg")) {
            try TryOnOutput.file("../elsewhere/a.jpg", in: out)
        }
        // The folder itself a link is the owner's choice of where it is: files in it are in it.
        let linked = folder.appending(path: "linked-out")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: out)
        #expect(try TryOnOutput.file("02-B-o01.jpg", in: linked) == linked.appending(path: "02-B-o01.jpg"))
    }

    @Test func aSetThatIsNotTheJSONIsRefused() throws {
        let set = try setFile(#"{ "people": "everyone" }"#)
        #expect(throws: TryOnRunnerError.unreadableSet("it isn't the JSON the usage shows")) {
            try TryOnPlan.load(options(set: set))
        }
    }

    // MARK: Sending

    @Test func withoutLiveNothingIsSent() async throws {
        let plan = try TryOnPlan.load(options(set: setFile()))
        #expect(!plan.sends)
        #expect(plan.runs.count == 2)
        var sent: [String] = []

        let outcomes = await plan.outcomes { run in
            sent.append(run.person.id)
            return run.person.id
        }

        #expect(sent.isEmpty)
        #expect(outcomes.isEmpty)
    }

    @Test func withLiveEachRunIsSentOnceInOrder() async throws {
        let plan = try TryOnPlan.load(options(set: setFile(), "--live", "--max", "2"))
        var sent: [String] = []

        let outcomes = await plan.outcomes { run in
            sent.append(run.person.id)
            return run.person.id + " in " + run.outfit.id
        }

        #expect(sent == ["A", "B"])
        #expect(outcomes == ["A in o01", "B in o01"])
    }

    // MARK: The background score

    /// A picture of one flat color.
    private func flat(_ gray: CGFloat, width: Int = 4, height: Int = 2) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor(white: gray, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }.cgImage!
    }

    @Test func theSameBackgroundScoresZeroAndBlackAgainstWhiteScoresOne() throws {
        let nobody = [Bool](repeating: false, count: 8)

        let same = try #require(BackgroundScore.compare(
            photo: flat(0.5), picture: flat(0.5), personInPhoto: nobody, personInPicture: nobody
        ))
        #expect(same == BackgroundScore.Result(score: 0, pixels: 8))

        let opposite = try #require(BackgroundScore.compare(
            photo: flat(0), picture: flat(1), personInPhoto: nobody, personInPicture: nobody
        ))
        #expect(opposite == BackgroundScore.Result(score: 1, pixels: 8))
    }

    /// 4 by 2: the left half black in the photo and white in the picture, the right half the same in both. With the
    /// person over the whole left half in either image, only the unchanged right half is compared.
    @Test func onlyPixelsOutsideThePersonInBothAreCounted() throws {
        let photo = halves(left: 0, right: 0.5)
        let picture = halves(left: 1, right: 0.5)
        let leftHalf = [true, true, false, false, true, true, false, false]
        let nobody = [Bool](repeating: false, count: 8)
        let leftColumn = [true, false, false, false, true, false, false, false]

        let whole = try #require(BackgroundScore.compare(
            photo: photo, picture: picture, personInPhoto: nobody, personInPicture: nobody
        ))
        #expect(whole.pixels == 8)
        #expect(abs(whole.score - 0.5) < 0.001, "half the pixels differ by the full range")

        for (inPhoto, inPicture) in [(leftHalf, nobody), (nobody, leftHalf), (leftHalf, leftHalf)] {
            let masked = try #require(BackgroundScore.compare(
                photo: photo, picture: picture, personInPhoto: inPhoto, personInPicture: inPicture
            ))
            #expect(masked == BackgroundScore.Result(score: 0, pixels: 4))
        }

        // The person over one column in each image, a different one: 6 pixels left, 2 of them changed.
        let secondColumn = [false, true, false, false, false, true, false, false]
        let partly = try #require(BackgroundScore.compare(
            photo: photo, picture: picture, personInPhoto: leftColumn, personInPicture: secondColumn
        ))
        #expect(partly == BackgroundScore.Result(score: 0, pixels: 4))
        let oneColumn = try #require(BackgroundScore.compare(
            photo: photo, picture: picture, personInPhoto: leftColumn, personInPicture: leftColumn
        ))
        #expect(oneColumn.pixels == 6)
        #expect(abs(oneColumn.score - 2.0 / 6.0) < 0.001)
    }

    @Test func aPictureOfAnotherSizeIsResizedToThePhotos() throws {
        let nobody = [Bool](repeating: false, count: 8)

        let result = try #require(BackgroundScore.compare(
            photo: flat(0.5), picture: flat(0.5, width: 40, height: 30), personInPhoto: nobody, personInPicture: nobody
        ))

        #expect(result == BackgroundScore.Result(score: 0, pixels: 8))
    }

    @Test func thereIsNoScoreWhenThePersonCoversEverythingOrTheMaskIsTheWrongSize() {
        let everywhere = [Bool](repeating: true, count: 8)
        let nobody = [Bool](repeating: false, count: 8)

        #expect(BackgroundScore.compare(
            photo: flat(0), picture: flat(1), personInPhoto: everywhere, personInPicture: nobody
        ) == nil)
        #expect(BackgroundScore.compare(
            photo: flat(0), picture: flat(1), personInPhoto: [false], personInPicture: nobody
        ) == nil)
    }

    private func halves(left: CGFloat, right: CGFloat) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 2), format: format).image { context in
            UIColor(white: left, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            UIColor(white: right, alpha: 1).setFill()
            context.fill(CGRect(x: 2, y: 0, width: 2, height: 2))
        }.cgImage!
    }

    // MARK: The results

    @Test func aResultsLineHoldsIdsAndMeasurementsOnly() throws {
        var result = TryOnResult(person: "A", outfit: "o01", status: "shown")
        result.problems = ["background_changed"]
        result.remaining = 17
        result.backgroundScore = 0.25
        (result.photoWidth, result.photoHeight) = (1152, 1536)
        (result.pictureWidth, result.pictureHeight) = (864, 1536)
        result.asks = 1

        let line = try result.line()

        #expect(!line.contains("\n"))
        let read = try JSONDecoder().decode(TryOnResult.self, from: Data(line.utf8))
        #expect(read == result)
        #expect(line.contains(#""photoWidth":1152"#) && line.contains(#""pictureWidth":864"#))
        let summary = TryOnResult.summary([result, TryOnResult(person: "B", outfit: "o01", status: "rejected")])
        #expect(summary.contains("background_changed"))
        #expect(summary.hasSuffix("1 of 2 shown"))
    }

    /// A picture shown with a piece drawn wrong: which piece, by its number in the set's outfit, in the results line
    /// and in the summary.
    @Test func aShownPicturesFindingsAreKeptWithTheirPieces() throws {
        var result = TryOnResult(person: "A", outfit: "o01", status: "shown")
        result.problems = ["piece_wrong", "piece_missing", "face_changed"]
        result.findings = [("piece_wrong", 2), ("piece_wrong", 3), ("piece_missing", nil)].map(TryOnResult.Finding.init)

        let line = try result.line()

        #expect(line.contains(#""findings":[{"piece":2,"problem":"piece_wrong"},{"piece":3,"problem":"piece_wrong"}"#))
        #expect(try JSONDecoder().decode(TryOnResult.self, from: Data(line.utf8)) == result)
        #expect(TryOnResult.summary([result]).contains("piece_wrong 2, piece_wrong 3, piece_missing, face_changed"))
    }
}
