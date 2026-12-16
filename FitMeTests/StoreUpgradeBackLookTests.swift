import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// `ItemRecord` as it was stored just before backs were read (commit 3aa08c8): with a back photo, and nothing about
/// how the back looks. Kept under the same type name, which is what a store goes by.
private enum BeforeBackLooks {
    @Model
    final class ItemRecord {
        @Attribute(.unique) var itemID: String
        var name: String
        var category: ItemCategory
        var subcategory: String?
        var colors: [StoredColor]
        var pattern: ItemPattern
        var formality: Int
        var warmth: Int
        var fit: Fit
        var isStatement: Bool
        var styleTags: [StyleTag]
        var waterResistant: Bool
        var fabric: Fabric?
        var metal: MetalTone?
        var isAvailable: Bool
        var wearCount: Int
        var lastWorn: Date?
        var addedAt: Date
        @Attribute(.externalStorage) var photo: Data?
        @Attribute(.externalStorage) var backPhoto: Data?
        @Attribute(.externalStorage) var cutout: Data?
        @Attribute(.externalStorage) var originalCutout: Data?
        @Attribute(.externalStorage) var studioCutout: Data?
        @Attribute(.externalStorage) var studioSource: Data?
        var studioSourceIsCrop: Bool?
        var studioNeckline: String?
        var studioState: StudioState?
        var studioFailure: String?
        var studioResent: Bool?
        var studioAttempt: String?
        var phoneColors: [StoredColor]?
        var ownerColors: [StoredColor]?
        var ownerSleeve: Sleeve?
        var sourceFingerprint: String?
        var brand: String?
        var productURL: URL?

        init(itemID: String, name: String, photo: Data, cutout: Data, backPhoto: Data) {
            self.itemID = itemID
            self.name = name
            category = .outerwear
            colors = [StoredColor(ItemColor(hex: "#5A3E2B"))]
            pattern = .solid
            formality = 3
            warmth = 3
            fit = .regular
            isStatement = false
            styleTags = [.classic]
            waterResistant = false
            fabric = .wool
            isAvailable = true
            wearCount = 5
            addedAt = Date(timeIntervalSince1970: 1_790_000_000)
            self.photo = photo
            self.backPhoto = backPhoto
            ownerSleeve = .long
            self.cutout = cutout
            studioState = .done
        }
    }
}

@MainActor
struct StoreUpgradeBackLookTests {
    /// Big enough to be kept outside the database file, as a real photo is.
    private let front = Data((0 ..< 200_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
    private let cutout = Data("tee cutout".utf8)
    private let back = Data((0 ..< 200_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })

    /// A closet whose piece already has a back photo opens with the photo and no look for it: not read, nothing
    /// said, counted by its front. A reading and the owner's word kept afterwards are there the next time.
    @Test func aBackPhotoFromBeforeBacksWereReadOpensUnreadAndKeepsALookAddedAfter() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FitMe-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "FitMe.store")

        try saveAsBeforeBackLooks(to: store)
        try readWhatWasThereAndKeepALook(in: store)

        // A later launch reads what that one wrote, from the file and not from a context that still holds it.
        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.backPhoto == back)
        #expect(record.backPhotoRevision == "a later photo")
        #expect(record.backReading == BackLook(pattern: .graphic, isStatement: true))
        #expect(record.ownerBackLook == BackLook(pattern: .stripe, isStatement: false))
        #expect(record.item.backLook == BackLook(pattern: .stripe, isStatement: false))
    }

    /// In its own scope so the old container is closed before the store is opened with today's models.
    private func saveAsBeforeBackLooks(to store: URL) throws {
        let old = try ModelContainer(
            for: Schema([
                BeforeBackLooks.ItemRecord.self,
                CaptureDraft.self,
                StyleProfileRecord.self,
                SavedOutfit.self,
                TripRecord.self,
                WearEntry.self,
                ChatMessage.self,
            ]),
            configurations: ModelConfiguration(url: store)
        )
        old.mainContext.insert(BeforeBackLooks.ItemRecord(
            itemID: "t1",
            name: "White tee",
            photo: front,
            cutout: cutout,
            backPhoto: back
        ))
        try old.mainContext.save()
    }

    /// The first launch after the update: the piece and its back photo as they were, and the new fields writable.
    private func readWhatWasThereAndKeepALook(in store: URL) throws {
        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.name == "White tee")
        #expect(record.wearCount == 5)
        #expect(record.photo == front)
        #expect(record.cutout == cutout)
        #expect(record.backPhoto == back)
        #expect(record.ownerSleeve == .long)
        #expect(record.backPhotoRevision == nil)
        #expect(record.backPattern == nil)
        #expect(record.backIsStatement == nil)
        #expect(record.ownerBackPattern == nil)
        #expect(record.ownerBackIsStatement == nil)
        #expect(record.item.backLook == nil)

        record.backPhotoRevision = "a later photo"
        record.backReading = BackLook(pattern: .graphic, isStatement: true)
        record.ownerBackLook = BackLook(pattern: .stripe, isStatement: false)
        try container.mainContext.save()
    }

    private static func open(_ store: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(Persistence.models), configurations: ModelConfiguration(url: store))
    }
}
