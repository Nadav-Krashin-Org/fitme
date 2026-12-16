import FitEngine
import Foundation
import SwiftData
@testable import FitMe

/// A closet on disk with something in every model, photos big enough to be kept outside the database file, and its
/// last change still in the write-ahead log: what an export has to carry whole.
@MainActor
struct ClosetFileFixture {
    let folder: URL
    let container: ModelContainer

    static let now = Date(timeIntervalSince1970: 1_796_731_200)
    /// The owner's pick of the tee's colors: brown, with some white.
    static let ownerColors = [
        StoredColor(ItemColor(hex: ColorFamily.brown.swatchHex, proportion: 0.7)),
        StoredColor(ItemColor(hex: ColorFamily.white.swatchHex, proportion: 0.3)),
    ]

    init() throws {
        folder = URL.temporaryDirectory.appending(path: "ClosetFile-\(UUID().uuidString)")
        container = try Persistence.makeContainer(url: folder.appending(path: "source/FitMe.store"))
        let context = container.mainContext
        let tee = Item(id: "tee", name: "Tee", category: .top, colors: [], formality: 2, warmth: 1)
        let item = ItemRecord(item: tee, photo: Self.photo(1), cutout: Self.photo(2), addedAt: Self.now)
        item.originalCutout = Self.photo(3)
        item.studioCutout = Self.photo(4)
        item.studioSource = Self.photo(5)
        item.backPhoto = Self.photo(12)
        item.backPhotoRevision = "the back photo"
        item.backReading = BackLook(pattern: .graphic, isStatement: true)
        item.ownerBackLook = BackLook(pattern: .stripe, isStatement: false)
        item.ownerColors = Self.ownerColors
        item.ownerSleeve = .long
        context.insert(item)
        let draft = CaptureDraft(originalImage: Self.photo(6), createdAt: Self.now)
        draft.photo = Self.photo(7)
        context.insert(draft)
        context.insert(StyleProfileRecord(updatedAt: Self.now))
        context.insert(SavedOutfit(outfit: Outfit(items: [tee]), occasion: .casual, savedAt: Self.now))
        context.insert(TripRecord(details: TripDetails(
            startDate: Self.now,
            stops: [TripStop(place: TripFixtures.lisbon, nights: 2)]
        )))
        let wear = WearEntry(outfit: Outfit(items: [tee]), occasion: .casual, wornOn: Self.now, previousLastWorn: [:])
        wear.photo = Self.photo(8)
        wear.photoAddedAt = Self.now
        context.insert(wear)
        context.insert(ChatMessage(
            order: 0,
            author: .user,
            text: "What goes with these?",
            photos: [Self.photo(9), Self.photo(10), Self.photo(11)],
            createdAt: Self.now
        ))
        try context.save()
        // Committed, and still in the WAL when the export copies the store.
        item.name = "Renamed tee"
        try context.save()
    }

    /// 300 kB of bytes that differ by `seed`: well over what SwiftData keeps inside the database file.
    static func photo(_ seed: UInt8) -> Data {
        Data((0 ..< 300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) ^ seed })
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Exports through Settings' model and returns the file.
    func export() async throws -> (model: ClosetExportModel, file: URL) {
        let model = ClosetExportModel(
            container: container,
            workFolder: folder.appending(path: "export"),
            now: { Self.now }
        )
        await model.export()
        guard case let .ready(file) = model.state else { throw FixtureError.notExported(model.state) }
        return (model, file)
    }

    enum FixtureError: Error {
        case notExported(ClosetExportModel.State)
    }
}
