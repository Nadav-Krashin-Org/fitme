import Foundation

/// Where the Mac tools may put private data: never inside a git checkout, where one `git add` too many would publish
/// it (the FitMe repository is public). Shared by the ingestion runner and the closet replay.
enum CheckoutGuard {
    /// The FitMe checkout the tools were built from (this file is `scripts/shared/CheckoutGuard.swift`).
    static let checkout = resolved(
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    )

    /// Whether `path` is `folder` or inside it; both resolved.
    static func isWithin(_ path: URL, _ folder: URL) -> Bool {
        path.path == folder.path || path.path.hasPrefix(folder.path + "/")
    }

    /// The git checkout `path` is in: the nearest folder, itself or above, holding a `.git` (a folder, or the file a
    /// worktree or submodule has). Nil when there's none.
    static func gitCheckout(holding path: URL) -> URL? {
        var folder = path
        while true {
            if FileManager.default.fileExists(atPath: folder.appending(path: ".git").path) {
                return folder
            }
            guard folder.pathComponents.count > 1 else { return nil }
            folder.deleteLastPathComponent()
        }
    }

    /// The path with every symbolic link in it resolved (`/tmp` is `/private/tmp`), including for a folder that
    /// doesn't exist yet: its nearest existing parent is resolved.
    static func resolved(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            rest.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        return rest.reduce(existing.resolvingSymlinksInPath()) { $0.appending(path: $1) }
    }
}
