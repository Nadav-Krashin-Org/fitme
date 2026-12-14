import Foundation

/// Runs the app's photo pipeline on a folder of photos, on the Mac with real Vision: what the closet's photo import
/// does on the phone, from the photo to the studio result. See `RunnerOptions.usage` and `make ingestion-run`.
///
/// Photos and everything made from them stay in the output folder, which must be outside the checkout and any other git
/// checkout. The report and the console hold measurements only, never image bytes.
@main
enum IngestionRunner {
    private static let photoTypes: Set<String> = ["jpg", "jpeg", "png", "heic"]

    static func main() async {
        do {
            try await run(RunnerOptions.parse(Array(CommandLine.arguments.dropFirst())))
        } catch {
            FileHandle.standardError.write(Data("IngestionRunner: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run(_ options: RunnerOptions) async throws {
        let out = CheckoutGuard.resolved(options.out)
        guard !CheckoutGuard.isWithin(out, CheckoutGuard.checkout)
        else { throw RunnerError.outInsideCheckout(out.path) }
        // Not in any other checkout either: the repository is public and the photos are private, so one `git add`
        // too many would publish them.
        if let repository = CheckoutGuard.gitCheckout(holding: out) {
            throw RunnerError.outInsideGitCheckout(out.path, repository: repository.path)
        }
        // The photos, or an earlier run being replayed, must never be inside the output or hold it.
        let input = switch options.mode {
        case let .live(photos, _): CheckoutGuard.resolved(photos)
        case let .replay(earlier, _, _), let .redraw(earlier, _): CheckoutGuard.resolved(earlier)
        }
        guard !CheckoutGuard.isWithin(out, input), !CheckoutGuard.isWithin(input, out) else {
            throw RunnerError.usage("--out must be apart from \(input.path): not it, inside it, or holding it")
        }
        try OutputFolder.claim(out)

        let records: [PhotoRecord]
        switch options.mode {
        case let .live(_, tagOnly):
            let services = try RunnerServices.live()
            let files = try FileManager.default.contentsOfDirectory(at: input, includingPropertiesForKeys: nil)
                .filter { isPhotoName($0.lastPathComponent) && options.includes($0.lastPathComponent) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            let heading = "Live run through \(RunnerServices.stagingProxy.host() ?? "the staging proxy"), " +
                "\(files.count) photos from \(input.path)."
            records = try await each(files, named: \.lastPathComponent, heading: heading, out: out) { run, file in
                try await run.live(file, services: services, tagOnly: tagOnly)
            }
        case let .replay(_, stages, rejudges):
            let judge = rejudges ? try RunnerServices.live().judge : nil
            let heading = "Replay of \(input.path), stages run again: " +
                "\(stages.map(\.rawValue).sorted().joined(separator: ", ")). " +
                (rejudges ? "Each drawing whose recorded pair still matched was judged again by the staging " +
                    "proxy (judge calls only, nothing drawn); the others are marked drawingUnpaired, with the reason." :
                    "Nothing was sent; each drawing goes by its saved verdict.")
            records = try await each(earlier(in: input, options), named: \.photo, heading: heading, out: out) {
                try await $0.replay($1, from: input.appending(path: $1.photo), stages: stages, judge: judge)
            }
        case let .redraw(_, fieldsFile):
            let services = try RunnerServices.live()
            let fields = try fieldsFile.map(StudioFields.init(contentsOf:)) ?? StudioFields()
            let heading = "Redraw of the saved uploads in \(input.path) through the staging proxy, with " +
                (fieldsFile.map { "the fields in \($0.path)" } ?? "the saved fields") + "."
            records = try await each(earlier(in: input, options), named: \.photo, heading: heading, out: out) {
                try await $0.redraw($1, from: input.appending(path: $1.photo), fields: fields, services: services)
            }
        }
        try ColorsReport.write(records, to: out)
        try ContactSheet.write(records, from: out)
        say("Wrote \(out.appending(path: RunReport.markdown).path) and \(out.appending(path: ContactSheet.file).path)")
    }

    /// Each item's photo run, in its folder, with the report written after each: a run stopped half-way keeps
    /// what it paid for.
    private static func each<Item>(
        _ items: [Item],
        named name: (Item) -> String,
        heading: String,
        out: URL,
        _ run: (PhotoRun, Item) async throws -> PhotoRecord
    ) async throws -> [PhotoRecord] {
        var records: [PhotoRecord] = []
        for item in items {
            let record = try await run(PhotoRun(folder: out.appending(path: name(item))), item)
            report(record)
            records.append(record)
            try RunReport.write(records, heading: heading, to: out)
        }
        try RunReport.write(records, heading: heading, to: out)
        return records
    }

    /// An earlier run's records, for the photos asked for.
    private static func earlier(in run: URL, _ options: RunnerOptions) throws -> [PhotoRecord] {
        try RunReport.read(from: run).filter { isPhotoName($0.photo) && options.includes($0.photo) }
    }

    /// One line per photo: its outcome and why.
    private static func report(_ record: PhotoRecord) {
        say("\(record.photo): \(record.outcome?.rawValue ?? "?") \(record.why)")
    }

    /// A line on the console, unbuffered, so a run sent to a file shows its progress as it goes.
    private static func say(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    /// A photo's file name, with no path in it: its folder in the output is emptied before it's written, so a name
    /// read from an earlier report must never lead out of it.
    private static func isPhotoName(_ name: String) -> Bool {
        !name.contains("/") && photoTypes.contains(URL(fileURLWithPath: name).pathExtension.lowercased())
    }
}

private extension RunnerOptions {
    func includes(_ photo: String) -> Bool {
        only?.contains(photo) ?? true
    }
}
