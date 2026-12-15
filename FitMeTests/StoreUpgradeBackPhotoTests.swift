import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// `ItemRecord` as 1.0.2 stored it, the newest release and what testers' closets are in
/// (`git show v1.0.2:FitMe/Models/ItemRecord.swift`): no back photo, and no colors set by hand. Kept under the same
/// type
/// name, which is what a store goes by.
private enum BeforeBackPhoto {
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
        var sourceFingerprint: String?
        var brand: String?
        var productURL: URL?

        init(itemID: String, name: String, photo: Data, cutout: Data) {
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
            self.cutout = cutout
            studioState = .done
        }
    }
}

@MainActor
struct StoreUpgradeBackPhotoTests {
    /// Big enough to be kept outside the database file, as a real photo is.
    private let front = Data((0 ..< 200_000).map { UInt8(truncatingIfNeeded: $0 &* 7) })
    private let cutout = Data("shirt jacket cutout".utf8)
    private let back = Data((0 ..< 200_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })

    /// A closet from before back photos opens with none on any piece and everything else as it was, and a back
    /// photo kept afterwards is there the next time.
    @Test func aClosetFromBeforeBackPhotosOpensWithoutOneAndKeepsOneAddedAfter() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FitMe-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "FitMe.store")

        try saveAsBeforeBackPhotos(to: store)
        try readWhatWasThereAndAddABack(in: store)

        // A later launch reads what that one wrote, from the file and not from a context that still holds it.
        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.backPhoto == back)
        #expect(record.photo == front)
    }

    /// In its own scope so the old container is closed before the store is opened with today's models.
    private func saveAsBeforeBackPhotos(to store: URL) throws {
        // With the other models that store had, unchanged since 1.0.2.
        let old = try ModelContainer(
            for: Schema([
                BeforeBackPhoto.ItemRecord.self,
                CaptureDraft.self,
                StyleProfileRecord.self,
                SavedOutfit.self,
                TripRecord.self,
                WearEntry.self,
                ChatMessage.self,
            ]),
            configurations: ModelConfiguration(url: store)
        )
        old.mainContext.insert(BeforeBackPhoto.ItemRecord(
            itemID: "j1",
            name: "Brown shirt jacket",
            photo: front,
            cutout: cutout
        ))
        try old.mainContext.save()
    }

    /// The first launch after the update: the piece as it was, no back photo, and the new field writable.
    private func readWhatWasThereAndAddABack(in store: URL) throws {
        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.name == "Brown shirt jacket")
        #expect(record.wearCount == 5)
        #expect(record.photo == front)
        #expect(record.cutout == cutout)
        #expect(record.studioState == .done)
        #expect(record.ownerColors == nil)
        #expect(record.ownerSleeve == nil)
        #expect(record.backPhoto == nil)

        record.backPhoto = back
        try container.mainContext.save()
    }

    private static func open(_ store: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(Persistence.models), configurations: ModelConfiguration(url: store))
    }
}
