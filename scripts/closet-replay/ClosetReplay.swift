import FitEngine
import Foundation

/// Runs the outfit engine over a fixed grid of days (`ReplayGrid`) on a closet exported from FitMe, and on the demo
/// closet beside it, and writes what looks wrong to a report: to find the engine's mistakes on a real closet before
/// its owner does. See `ReplayOptions.usage` and `make closet-replay`.
///
/// The closet is unpacked into a private temporary folder, read with the app's own code, and the folder deleted
/// before the engine runs. The report names the closet's pieces, so it is written outside any git checkout; the
/// terminal gets counts only.
@main
@MainActor
enum ClosetReplay {
    private static let demoCloset = CheckoutGuard.checkout.appending(path: "FitMe/DemoData/DemoCloset.json")
    /// The engine tests' women's closet, read from the checkout like the demo closet: the tool has no bundle.
    private static let womensCloset = CheckoutGuard.checkout
        .appending(path: "Packages/FitEngine/Tests/FitEngineTests/Fixtures/womens-closet.json")

    /// A test closet `--check` sends through the app's exporter and back through the replay, with a profile that has
    /// a setting in it, so reading the profile back is checked too.
    private struct Sample {
        let name: String
        let file: URL
        let profile: StyleProfile
    }

    private static let womensSample = Sample(
        name: "The women's test closet",
        file: womensCloset,
        profile: StyleProfile(preferences: StylePreferences(wardrobe: .womenswear))
    )

    /// Only the closets in this checkout: `--check` is what CI runs, and never reads an export.
    private static let samples = [
        Sample(name: "The demo closet", file: demoCloset, profile: StyleProfile(temperatureFeel: .runsWarm)),
        womensSample,
    ]

    static func main() {
        do {
            switch try ReplayOptions.parse(Array(CommandLine.arguments.dropFirst())) {
            case let .replay(file, out):
                try replay(CheckoutGuard.resolved(file), named: "Your closet", out: CheckoutGuard.resolved(out))
            case .check: try check()
            }
        } catch {
            warn(error)
            exit(1)
        }
    }

    @discardableResult
    private static func replay(_ file: URL, named name: String, out: URL) throws -> ReplayReport {
        try refuseCheckout(out, "the report folder")
        let demo = try items(demoCloset)
        let closet = try PrivateFolder.using { try ExportedCloset.read(file, in: $0) }
        // Dressed as of the export, so a replay of the same file gives the same report on any later day.
        let date = closet.manifest.createdAt
        let report = ReplayReport(
            closet: closet,
            replayed: ReplayGrid.run(closet: closet.items, profile: closet.profile, date: date),
            demoPieces: demo.count,
            demo: ReplayGrid.run(closet: demo, profile: StyleProfile(), date: date)
        )
        try ReportFolder.write(report.markdown, named: ReplayReport.fileName, in: out)
        say(ReplayReport.counts(name, pieces: closet.items.count, report.replayed))
        say(ReplayReport.counts("Demo closet", pieces: demo.count, report.demo))
        say("Wrote \(ReplayReport.fileName) to the folder given.")
        return report
    }

    /// Each test closet through the app's exporter and back through the replay: every piece as it was tagged, the
    /// profile's wardrobe and temperature feel, the report owner-only, and nothing found that isn't explained.
    private static func check() throws {
        try checkThatABrokenClosetIsCaught()
        for sample in samples {
            try check(sample, pieces: items(sample.file))
            say("\(sample.name) replayed as exported, with nothing found that isn't explained.")
        }
    }

    /// Both test closets have nothing unexplained, so a gate that stopped failing would pass unseen. The women's
    /// closet without its shoes can't be dressed on any day, for no reason the rule explains: the same check must
    /// fail on it. Only the outcome is printed, not its findings.
    private static func checkThatABrokenClosetIsCaught() throws {
        let shoeless = try items(womensSample.file).filter { $0.category != .shoes }
        let broken = Sample(
            name: "The women's test closet without its shoes",
            file: womensSample.file,
            profile: womensSample.profile
        )
        do {
            try check(broken, pieces: shoeless)
        } catch ReplayError.unexplainedFindings {
            say("A broken closet is caught.")
            return
        }
        throw ReplayError.checkFailed("the gate let a broken closet through")
    }

    private static func check(_ sample: Sample, pieces: [Item]) throws {
        try PrivateFolder.using { folder in
            let file = folder.appending(path: "sample.\(ClosetFile.fileExtension)")
            try SampleCloset.write(
                pieces,
                profile: sample.profile,
                to: file,
                workingIn: folder.appending(path: "export")
            )
            let out = folder.appending(path: "report")
            let report = try replay(file, named: sample.name, out: out)
            let read = report.closet
            try checkOwnerOnly(out)
            let byID = Dictionary(uniqueKeysWithValues: read.items.map { ($0.id, $0) })
            guard read.items.count == pieces.count, pieces.allSatisfy({ byID[$0.id]?.hasSameTags(as: $0) == true })
            else {
                throw ReplayError.checkFailed(
                    "\(sample.name): \(read.items.count) of \(pieces.count) pieces read back as tagged"
                )
            }
            guard read.profile.preferences.wardrobe == sample.profile.preferences.wardrobe,
                  read.profile.temperatureFeel == sample.profile.temperatureFeel
            else { throw ReplayError.checkFailed("\(sample.name): the profile's settings weren't read back") }
            let unexplained = report.replayed.unexplainedFindings(in: read.items)
            guard unexplained.isEmpty else {
                throw ReplayError.unexplainedFindings(sample.name, unexplained.map(describe))
            }
        }
    }

    /// "No outfit, With Black blazer: Casual, 3°, dry. Nothing was offered."
    private static func describe(_ finding: ReplayGrid.Finding) -> String {
        let outfit = finding.pieces.isEmpty ? "" : " " + finding.pieces.joined(separator: " + ") + "."
        return "\(finding.kind.title), \(ReplayReport.describe(finding.day)).\(outfit) \(finding.why)"
    }

    /// The folder the replay made is 0700, and holds the report alone, at 0600.
    private static func checkOwnerOnly(_ out: URL) throws {
        let manager = FileManager.default
        let permissions = { (url: URL) in
            try (manager.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue
        }
        guard try permissions(out) == 0o700,
              try permissions(out.appending(path: ReplayReport.fileName)) == 0o600,
              try manager.contentsOfDirectory(atPath: out.path) == [ReplayReport.fileName]
        else { throw ReplayError.checkFailed("the report or its folder can be read by others, or isn't alone") }
    }

    /// Read as the app reads the demo closet (`DemoCloset.items`), from this checkout: a command-line tool has no
    /// bundle.
    private static func items(_ file: URL) throws -> [Item] {
        try JSONDecoder().decode([Item].self, from: Data(contentsOf: file))
    }

    /// Closet data goes nowhere near a git checkout: the FitMe repository is public, and one `git add` too many
    /// would publish it.
    static func refuseCheckout(_ path: URL, _ what: String) throws {
        guard !CheckoutGuard.isWithin(path, CheckoutGuard.checkout), CheckoutGuard.gitCheckout(holding: path) == nil
        else { throw ReplayError.insideCheckout(what) }
    }

    /// A line on the terminal, unbuffered.
    private static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    /// The kind of failure only: no path and no name from the closet file, since the terminal's output can end up
    /// in logs.
    static func warn(_ error: Error) {
        FileHandle.standardError.write(Data("ClosetReplay: \(describe(error))\n".utf8))
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case let error as ReplayError: error.description
        case let error as ClosetImportReader.ReadError: "the closet file can't be read: \(error.kind)"
        default: "failed (\((error as NSError).domain) error \((error as NSError).code))"
        }
    }
}
