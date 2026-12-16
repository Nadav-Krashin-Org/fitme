import Foundation

/// One run's line in `results.jsonl`: ids, what happened and measurements. Never an image, a path or anything of the
/// install's.
struct TryOnResult: Codable, Equatable {
    var person: String
    var outfit: String
    /// "shown", or how it ended without a picture ("rejected", "unchecked", "monthUsed", ...), "writeFailed" when a
    /// picture came and couldn't be written, or "notSent" with `reason` when the photo or a piece couldn't be prepared.
    var status: String
    var reason: String?
    /// The check's codes ("background_changed"), when a picture was shown.
    var problems: [String] = []
    /// The picture's file in the output folder, when one was shown.
    var picture: String?
    var remaining: Int?
    var drawMilliseconds: Double?
    var judgeMilliseconds: Double?
    var judgeTokens: Int?
    /// From asking to the answer, in seconds, every ask of this run together.
    var seconds: Double?
    /// How many times the run was asked for (more than one after "still being made").
    var asks: Int = 0
    var backgroundScore: Double?
    var backgroundPixels: Int?
    /// The sent photo's and the picture's sizes in pixels. The background score stretches the picture to the photo's
    /// size, so a picture of another shape scores worse for that alone.
    var photoWidth: Int?
    var photoHeight: Int?
    var pictureWidth: Int?
    var pictureHeight: Int?

    static let file = "results.jsonl"

    func line() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try String(decoding: encoder.encode(self), as: UTF8.self)
    }

    /// A table of the runs, for the console and `summary.txt`.
    static func summary(_ results: [TryOnResult]) -> String {
        func cell(_ text: String, _ width: Int) -> String {
            text.padding(toLength: max(width, text.count), withPad: " ", startingAt: 0)
        }
        let header = [
            cell("person", 8),
            cell("outfit", 8),
            cell("status", 14),
            cell("background", 10),
            cell("draw s", 7),
            cell("check s", 7),
            cell("left", 5),
            "problems",
        ]
        var lines = [header.joined(separator: "  ")]
        for result in results {
            let seconds = { (milliseconds: Double?) in
                milliseconds.map { String(format: "%.1f", $0 / 1000) } ?? "-"
            }
            lines.append([
                cell(result.person, 8),
                cell(result.outfit, 8),
                cell(result.status, 14),
                cell(result.backgroundScore.map { String(format: "%.3f", $0) } ?? "-", 10),
                cell(seconds(result.drawMilliseconds), 7),
                cell(seconds(result.judgeMilliseconds), 7),
                cell(result.remaining.map(String.init) ?? "-", 5),
                (result.problems + [result.reason].compactMap(\.self)).joined(separator: ", "),
            ].joined(separator: "  "))
        }
        let shown = results.count(where: { $0.status == "shown" })
        lines.append("\(shown) of \(results.count) shown")
        return lines.joined(separator: "\n")
    }
}

/// Where the runner writes: only inside `--out`, wherever its links lead.
enum TryOnOutput {
    /// The file `name` in `out`, refused when it resolves to somewhere else: a symbolic link left in the folder
    /// (the file itself, or the folder) would send a picture of a person to wherever it points.
    static func file(_ name: String, in out: URL) throws -> URL {
        let folder = CheckoutGuard.resolved(out)
        let file = out.appending(path: name)
        // Asked of the name itself: a link to a file that doesn't exist yet resolves to nothing, and a write would
        // still follow it.
        let isLink = (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
        guard !name.contains("/"), !isLink, CheckoutGuard.resolved(file).path == folder.appending(path: name).path
        else { throw TryOnRunnerError.outsideOutput(name) }
        return file
    }
}
