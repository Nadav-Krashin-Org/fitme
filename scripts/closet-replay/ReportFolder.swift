import Darwin
import Foundation

/// The report names the closet's pieces, so no one else can read it, not even for a moment: a folder the replay
/// makes is owner-only from the start, and the report is written to an owner-only file beside its place, then
/// renamed into it.
@MainActor
enum ReportFolder {
    static func write(_ text: String, named name: String, in out: URL) throws {
        try makeIfNeeded(out)
        let staging = out.appending(path: ".\(name).\(UUID().uuidString)")
        let descriptor = open(staging.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard descriptor >= 0 else { throw ReplayError.reportNotWritten(errno) }
        do {
            let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            try handle.write(contentsOf: Data(text.utf8))
            try handle.close()
            guard rename(staging.path, out.appending(path: name).path) == 0 else {
                throw ReplayError.reportNotWritten(errno)
            }
        } catch {
            do {
                try FileManager.default.removeItem(at: staging)
            } catch {
                ClosetReplay.warn(ReplayError.partialReportLeftBehind)
            }
            throw error
        }
    }

    /// A folder that exists already is the user's own and keeps its permissions.
    private static func makeIfNeeded(_ out: URL) throws {
        guard !FileManager.default.fileExists(atPath: out.path) else { return }
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard mkdir(out.path, 0o700) == 0 else { throw ReplayError.reportNotWritten(errno) }
    }
}
