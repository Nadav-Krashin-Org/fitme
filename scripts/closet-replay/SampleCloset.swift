import FitEngine
import Foundation
import SwiftData

/// A test closet as a closet file, made the way Settings' Export closet makes one: a SwiftData store of the app's
/// models, copied by `ClosetSnapshot` and packed by `ClosetArchiveWriter`. `make test-replay` replays it.
enum SampleCloset {
    @MainActor
    static func write(_ items: [Item], profile: StyleProfile, to file: URL, workingIn folder: URL) throws {
        let store = folder.appending(path: "store").appending(path: ClosetFile.storeName)
        let container = try Persistence.makeContainer(url: store)
        let context = container.mainContext
        for item in items {
            context.insert(ItemRecord(item: item, addedAt: sampleDate))
        }
        context.insert(StyleProfileRecord(profile: profile, updatedAt: sampleDate))
        try context.save()
        let snapshot = folder.appending(path: "snapshot")
        try ClosetSnapshot.copy(container, into: snapshot)
        try ClosetArchiveWriter.write(
            snapshot: snapshot,
            manifest: .thisApp(createdAt: sampleDate),
            to: file,
            progress: { _ in }
        )
    }

    /// A fixed day, so two samples replay the same.
    private static let sampleDate = Date(timeIntervalSince1970: 1_790_000_000)
}
