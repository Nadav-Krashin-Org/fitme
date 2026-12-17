import Foundation

/// What the try-on runner was asked to do, from its command line.
struct TryOnRunnerOptions: Equatable {
    let set: URL
    let out: URL
    /// Whether anything is sent. Without it the runner prepares and checks everything and sends nothing.
    let live: Bool
    /// The most runs this invocation may send: each can draw one picture, which costs money.
    let max: Int?

    static let usage = """
    usage: TryOnRunner --set <set.json> --out <folder> [--live --max <n>]

      --set   a JSON file naming the photos of people, the outfits (each piece's picture, role and,
              for clothes, an optional fit: slim, regular, relaxed or oversized) and which
              person tries which outfit:
                { "people": [{ "id": "A", "photo": "/abs/path.jpg" }],
                  "outfits": [{ "id": "o01", "pieces": [{ "image": "/abs/path.png", "role": "top", "fit": "oversized" }] }],
                  "runs": [["A", "o01"]] }
      --out   where the pictures, results.jsonl and the summary go
      --live  sends each run to the staging proxy (a drawing and a check per run). Without it nothing is
              sent: the runner prepares every photo as the app does, runs the photo checks, and prints what
              it would send
      --max   required with --live: the runner refuses to start when the set has more runs than this
    The set file and the output folder must be outside every git checkout: they hold photos of people.
    """

    static func parse(_ arguments: [String]) throws -> TryOnRunnerOptions {
        var values: [String: String] = [:]
        var live = false
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            switch argument {
            case "--live":
                live = true
            case "--set", "--out", "--max":
                guard let value = rest.popFirst() else { throw TryOnRunnerError.usage("\(argument) needs a value") }
                values[argument] = value
            default:
                throw TryOnRunnerError.usage("unknown argument \(argument)")
            }
        }
        guard let set = values["--set"] else { throw TryOnRunnerError.usage("--set is required") }
        guard let out = values["--out"] else { throw TryOnRunnerError.usage("--out is required") }
        var max: Int?
        if let given = values["--max"] {
            guard let number = Int(given), number > 0 else {
                throw TryOnRunnerError.usage("--max must be a number above zero")
            }
            max = number
        }
        guard !live || max != nil else { throw TryOnRunnerError.usage("--live needs --max <n>") }
        return TryOnRunnerOptions(
            set: URL(fileURLWithPath: set),
            out: URL(fileURLWithPath: out),
            live: live,
            max: max
        )
    }
}

enum TryOnRunnerError: Error, Equatable, CustomStringConvertible {
    case usage(String)
    /// A path that must stay private is inside a git checkout, where one `git add` too many would publish it.
    case insideGitCheckout(String, repository: String)
    case unreadableSet(String)
    case invalidSet(String)
    case tooManyRuns(runs: Int, max: Int)
    /// A file the runner would write resolves to somewhere outside `--out` (a symbolic link in it).
    case outsideOutput(String)

    var description: String {
        switch self {
        case let .usage(problem): "\(problem)\n\(TryOnRunnerOptions.usage)"
        case let .insideGitCheckout(path, repository):
            "\(path) is inside the git checkout \(repository): keep photos of people outside every checkout"
        case let .unreadableSet(why): "the set file can't be read: \(why)"
        case let .invalidSet(why): "the set file is wrong: \(why)"
        case let .tooManyRuns(runs, max): "the set has \(runs) runs and --max allows \(max): nothing was sent"
        case let .outsideOutput(name): "\(name) would be written outside --out (a link in it): not written"
        }
    }
}
