import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// The models as stored before studio photos (the shape of 0.9.3 and after): no studio fields on an item or a draft.
/// Kept under the same type names, which is what a store goes by.
private enum BeforeStudio {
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
        var sourceFingerprint: String?
        var brand: String?
        var productURL: URL?

        init(itemID: String, name: String, cutout: Data) {
            self.itemID = itemID
            self.name = name
            category = .outerwear
            colors = [StoredColor(ItemColor(hex: "#5A3E2B"))]
            pattern = .solid
            formality = 3
            warmth = 3
            fit = .regular
            isStatement = false
            styleTags = [.edgy]
            waterResistant = false
            fabric = .leather
            isAvailable = true
            wearCount = 7
            addedAt = Date(timeIntervalSince1970: 1_790_000_000)
            self.cutout = cutout
        }
    }

    @Model
    final class CaptureDraft {
        @Attribute(.unique) var draftID: String
        var status: FitMe.CaptureDraft.Status
        var errorMessage: String?
        var createdAt: Date
        @Attribute(.externalStorage) var originalImage: Data
        @Attribute(.externalStorage) var photo: Data?
        @Attribute(.externalStorage) var cutout: Data?
        var colors: [StoredColor]
        var tags: ItemTags?
        var fingerprint: String?
        var brand: String?
        var productURL: URL?

        init(draftID: String, cutout: Data) {
            self.draftID = draftID
            status = .ready
            createdAt = Date(timeIntervalSince1970: 1_790_000_000)
            originalImage = Data([1, 2, 3])
            self.cutout = cutout
            colors = []
        }
    }
}

@MainActor
struct StoreUpgradeStudioTests {
    private let jacket = Data("biker jacket cutout".utf8)
    private let tee = Data("tee cutout".utf8)

    @Test func aClosetFromBeforeStudioPhotosOpensUntouchedAndTakesThem() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FitMe-upgrade-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "FitMe.store")

        try saveAsBeforeStudio(to: store)
        try readWhatWasThereAndAddAStudioPhoto(in: store)

        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.studioState == .done)
        #expect(record.cutout == Data("studio".utf8))
        #expect(record.originalCutout == jacket)
        let draft = try #require(try container.mainContext.fetch(FetchDescriptor<CaptureDraft>()).first)
        #expect(draft.studioState == .failed)
        #expect(draft.studioFailureKind == .unusable)
    }

    /// Why a studio photo failed is kept on disk, on a draft and on a closet piece.
    @Test func whyAStudioPhotoFailedIsKept() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "FitMe-failure-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "FitMe.store")
        try saveFailures(to: store)

        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.studioFailureKind == .limitMonth)
        #expect(record.studioResent == false)
        let draft = try #require(try container.mainContext.fetch(FetchDescriptor<CaptureDraft>()).first)
        #expect(draft.studioFailureKind == .mismatch)
        #expect(draft.studioResent == true, "a drawing sent again at launch stays marked on disk")
        #expect(draft.attempt?.id == "0E6A41C2-6D8B-4A55-9C1E-2B7D3F4A5B6C")
        #expect(record.studioAttempt == "not an attempt this build can read" && record.attempt == nil)
        #expect(record.phoneColors == [StoredColor(ItemColor(hex: "#6F8FB8"))])
        #expect(record.ownerColors == [StoredColor(ItemColor(hex: ColorFamily.brown.swatchHex))])
    }

    /// In its own scope so the container is closed before the store is opened again.
    private func saveFailures(to store: URL) throws {
        let container = try Self.open(store)
        let record = ItemRecord(
            item: Item(id: "i1", name: "Tee", category: .top, colors: [], formality: 2, warmth: 1),
            cutout: tee
        )
        record.studioState = .failed
        record.studioFailure = StudioFailure.limitMonth.rawValue
        let draft = FitMe.CaptureDraft(originalImage: Data([1]))
        draft.studioState = .failed
        draft.studioFailure = StudioFailure.mismatch.rawValue
        draft.studioResent = true
        record.studioResent = false
        draft.studioAttempt = #"{"id":"0E6A41C2-6D8B-4A55-9C1E-2B7D3F4A5B6C","background":"white"}"#
        record.studioAttempt = "not an attempt this build can read"
        record.phoneColors = [StoredColor(ItemColor(hex: "#6F8FB8"))]
        record.ownerColors = [StoredColor(ItemColor(hex: ColorFamily.brown.swatchHex))]
        container.mainContext.insert(record)
        container.mainContext.insert(draft)
        try container.mainContext.save()
    }

    private static func open(_ store: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(Persistence.models), configurations: ModelConfiguration(url: store))
    }

    /// In its own scope so the old container is closed before the store is opened with today's models.
    private func saveAsBeforeStudio(to store: URL) throws {
        let old = try ModelContainer(
            for: Schema([BeforeStudio.ItemRecord.self, BeforeStudio.CaptureDraft.self]),
            configurations: ModelConfiguration(url: store)
        )
        old.mainContext.insert(BeforeStudio.ItemRecord(itemID: "j1", name: "Brown biker jacket", cutout: jacket))
        old.mainContext.insert(BeforeStudio.CaptureDraft(draftID: "d1", cutout: tee))
        try old.mainContext.save()
    }

    /// The first launch after the update: everything as it was, nothing tried, and the new fields writable.
    private func readWhatWasThereAndAddAStudioPhoto(in store: URL) throws {
        let container = try Self.open(store)
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(record.name == "Brown biker jacket")
        #expect(record.wearCount == 7)
        #expect(record.cutout == jacket)
        #expect(record.studioState == nil)
        #expect(record.originalCutout == nil && record.studioCutout == nil && record.studioSource == nil)
        #expect(record.studioSourceIsCrop == nil)
        let draft = try #require(try container.mainContext.fetch(FetchDescriptor<CaptureDraft>()).first)
        #expect(draft.cutout == tee)
        #expect(draft.studioState == nil)
        #expect(record.studioFailure == nil && draft.studioFailure == nil)
        #expect(record.studioResent == nil && draft.studioResent == nil)
        #expect(record.studioAttempt == nil && draft.studioAttempt == nil)
        #expect(record.phoneColors == nil && draft.phoneColors == nil)
        #expect(record.ownerColors == nil)
        #expect(record.item.colors.map(\.hex) == ["#5A3E2B"], "with no pick, the piece keeps its measured colors")

        record.acceptStudio(Data("studio".utf8))
        draft.studioState = .failed
        draft.studioFailure = StudioFailure.unusable.rawValue
        try container.mainContext.save()
    }
}
