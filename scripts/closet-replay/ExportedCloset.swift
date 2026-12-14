import FitEngine
import Foundation
import SwiftData

/// A closet read from a closet file by the app's own code: its import reader, its models and its mapping to the
/// engine's values, so the replay sees what Today sees.
struct ExportedCloset {
    let manifest: ClosetFileManifest
    /// In the order Today's query reads them (by when they were added).
    let items: [Item]
    /// The wardrobe, the temperature feel and what was learned from reactions, as Today reads them.
    let profile: StyleProfile

    /// Unpacks `file` into `folder`, which must be private, and opens the store as the app opens one. Read-write:
    /// an export made before a model gained a property needs SwiftData's migration, which writes to the store, and
    /// this copy is thrown away after.
    @MainActor
    static func read(_ file: URL, in folder: URL) throws -> ExportedCloset {
        let unpacked = folder.appending(path: "closet")
        let manifest = try ClosetImportReader.unpack(file, into: unpacked)
        let store = unpacked.appending(path: ClosetFile.storeFolder).appending(path: ClosetFile.storeName)
        let container = try Persistence.makeContainer(url: store)
        let context = ModelContext(container)
        let records = try context.fetch(FetchDescriptor<ItemRecord>(sortBy: [SortDescriptor(\.addedAt)]))
        guard !records.isEmpty else { throw ReplayError.emptyCloset }
        let profile = try context.fetch(FetchDescriptor<StyleProfileRecord>()).first?.profile ?? StyleProfile()
        return ExportedCloset(manifest: manifest, items: records.map(\.item), profile: profile)
    }
}
