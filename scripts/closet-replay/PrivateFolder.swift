import Foundation

/// A folder only this user can open, in the temporary folder, for an unpacked closet: its photos and its store are
/// private. Deleted when the work in it ends, whether it went well or not.
enum PrivateFolder {
    @MainActor
    static func using<T>(_ work: (URL) throws -> T) throws -> T {
        let folder = CheckoutGuard.resolved(FileManager.default.temporaryDirectory)
            .appending(path: "fitme-closet-replay-\(UUID().uuidString)")
        try ClosetReplay.refuseCheckout(folder, "the temporary folder")
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        let outcome = Result { try work(folder) }
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            // The run's own failure says more; the folder left behind is still worth a line.
            guard case let .failure(failure) = outcome else { throw ReplayError.leftBehind }
            ClosetReplay.warn(ReplayError.leftBehind)
            throw failure
        }
        return try outcome.get()
    }
}
