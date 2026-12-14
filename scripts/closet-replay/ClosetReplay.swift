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

    static func main() {
        do {
            switch try ReplayOptions.parse(Array(CommandLine.arguments.dropFirst())) {
            case let .replay(file, out): try replay(CheckoutGuard.resolved(file), out: CheckoutGuard.resolved(out))
            case .check: try check()
            }
        } catch {
            warn(error)
            exit(1)
        }
    }

    @discardableResult
    private static func replay(_ file: URL, out: URL) throws -> ReplayReport {
        try refuseCheckout(out, "the report folder")
        let demo = try demoItems()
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
        say(ReplayReport.counts("Your closet", pieces: closet.items.count, report.replayed))
        say(ReplayReport.counts("Demo closet", pieces: demo.count, report.demo))
        say("Wrote \(ReplayReport.fileName) to the folder given.")
        return report
    }

    /// The demo closet through the app's exporter and back through the replay: every piece as it was tagged, the
    /// profile's setting, and the report owner-only.
    private static func check() throws {
        let demo = try demoItems()
        try PrivateFolder.using { folder in
            let file = folder.appending(path: "sample.\(ClosetFile.fileExtension)")
            try SampleCloset.write(demo, to: file, workingIn: folder.appending(path: "export"))
            let out = folder.appending(path: "report")
            let read = try replay(file, out: out).closet
            try checkOwnerOnly(out)
            let byID = Dictionary(uniqueKeysWithValues: read.items.map { ($0.id, $0) })
            guard read.items.count == demo.count, demo.allSatisfy({ byID[$0.id]?.hasSameTags(as: $0) == true }) else {
                throw ReplayError.checkFailed("\(read.items.count) of \(demo.count) pieces read back as tagged")
            }
            guard read.profile.temperatureFeel == SampleCloset.profile.temperatureFeel else {
                throw ReplayError.checkFailed("the profile's temperature feel wasn't read back")
            }
        }
        say("The sample closet replayed as exported.")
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

    /// Read as the app reads it (`DemoCloset.items`), from this checkout: a command-line tool has no bundle.
    private static func demoItems() throws -> [Item] {
        try JSONDecoder().decode([Item].self, from: Data(contentsOf: demoCloset))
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
