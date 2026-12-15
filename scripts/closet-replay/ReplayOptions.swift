import Foundation

/// What the closet replay was asked to do, from its command line.
enum ReplayOptions {
    /// The engine's grid on an exported closet and on the demo closet, with a report in `out`.
    case replay(file: URL, out: URL)
    /// The demo closet and the engine tests' women's closet, each exported by the app's own exporter and replayed,
    /// all in a private temporary folder that is deleted after; fails on any finding that isn't explained. What CI
    /// runs (`make test-replay`), so a change to the stored models or the engine can't break the replay unseen.
    case check

    static let usage = """
    usage: ClosetReplay --file <closet.fitmecloset> --out <folder>
           ClosetReplay --check

      --file   a closet exported from FitMe's Settings (Export closet); unpacked into a private temporary folder
               that is deleted when the run ends
      --out    where the report goes (\(ReplayReport.fileName)); outside the FitMe checkout and any other git
               checkout, since it names the closet's pieces
      --check  exports the demo closet and the women's test closet with the app's own exporter and replays them,
               in a temporary folder; fails on any finding that isn't explained
    Only counts go to the terminal: its output can end up in logs. An interrupted run can leave a private (0700)
    folder named fitme-closet-replay-* in the temporary folder.
    """

    static func parse(_ arguments: [String]) throws -> ReplayOptions {
        guard arguments != ["--check"] else { return .check }
        var values: [String: String] = [:]
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            guard ["--file", "--out"].contains(argument)
            else { throw ReplayError.usage("unknown argument \(argument)") }
            guard let value = rest.popFirst() else { throw ReplayError.usage("\(argument) needs a value") }
            values[argument] = value
        }
        guard let file = values["--file"], let out = values["--out"] else {
            throw ReplayError.usage("give either --file with --out, or --check alone")
        }
        return .replay(file: URL(fileURLWithPath: file), out: URL(fileURLWithPath: out))
    }
}

enum ReplayError: Error, CustomStringConvertible {
    case usage(String)
    /// Which folder would have been inside a git checkout.
    case insideCheckout(String)
    case emptyCloset
    /// The unpacked closet's temporary folder couldn't be deleted.
    case leftBehind
    case reportNotWritten(Int32)
    case partialReportLeftBehind
    /// The sample closet didn't come back as it went in.
    case checkFailed(String)
    /// The test closet named, and what was found on it that isn't explained, one line each.
    case unexplainedFindings(String, [String])

    var description: String {
        switch self {
        case let .usage(problem): "\(problem)\n\n\(ReplayOptions.usage)"
        case let .insideCheckout(what):
            "refusing to put closet data in \(what): it's inside a git checkout, where it could be committed"
        case .emptyCloset: "the closet file holds no pieces"
        case .leftBehind:
            "couldn't delete the unpacked closet: delete the fitme-closet-replay-* folder in the temporary folder"
        case let .reportNotWritten(code): "couldn't write the report (errno \(code))"
        case .partialReportLeftBehind: "a partly written report may be left, hidden, in the folder given"
        case let .checkFailed(problem): "the sample closet didn't replay as exported: \(problem)"
        case let .unexplainedFindings(closet, findings):
            "\(closet) replayed with findings nothing explains:\n" + findings.map { "  - \($0)" }
                .joined(separator: "\n")
        }
    }
}

extension ClosetImportReader.ReadError {
    /// What went wrong, without the entry's name: it comes from the file.
    var kind: String {
        switch self {
        case .unreadable: "not a closet file, or cut short"
        case .noManifest: "no manifest"
        case let .unknownFormat(version): "a format this build doesn't know (\(version))"
        case .unexpectedEntry: "an entry FitMe doesn't write"
        case .doesNotMatchManifest: "its files differ from its manifest"
        case .noStore: "no store"
        case .tooLarge: "too large"
        }
    }
}
