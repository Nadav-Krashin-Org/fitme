import FitEngine
import Foundation
import os
import SwiftData
import Testing
import UIKit
@testable import FitMe

/// A kept studio photo shows the piece alone, so its colors are the piece's: a jacket photographed worn measured the
/// clothes under it too (the owner: "the jacket is brown and is showing inside the blue").
@MainActor
struct StudioColorTests {
    let container = try! Persistence.makeInMemoryContainer()

    static let source = Data("source".utf8) + Data([1])
    /// What the phone measured on the worn jacket: the jeans and the cami under it.
    static let phoneBlue = [ItemColor(hex: "#6F8FB8", proportion: 0.6), ItemColor(hex: "#A9C4E0", proportion: 0.4)]
    static let brown = UIColor(red: 0.40, green: 0.24, blue: 0.13, alpha: 1)
    static let green = UIColor(red: 0.15, green: 0.50, blue: 0.20, alpha: 1)

    /// A cut-out piece: a solid square of `color` on a transparent square, as a studio cut-out is stored.
    static func piece(_ color: UIColor?) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128), format: format).pngData { context in
            guard let color else { return }
            color.setFill()
            context.fill(CGRect(x: 24, y: 24, width: 80, height: 80))
        }
    }

    static func families(_ colors: [StoredColor]?) -> Set<ColorFamily> {
        Set((colors ?? []).map { ItemColor(hex: $0.hex, proportion: $0.proportion).displayFamily })
    }

    /// A closet piece measured blue by the phone, with something to draw from.
    func record(
        category: ItemCategory = .outerwear,
        metal: MetalTone? = nil,
        name: String = "Brown leather biker jacket"
    ) throws -> ItemRecord {
        var item = Item(
            id: UUID().uuidString,
            name: name,
            category: category,
            colors: Self.phoneBlue,
            formality: 3,
            warmth: 3
        )
        item.metal = metal
        let record = ItemRecord(item: item, cutout: Data("cutout".utf8))
        record.startStudio(phoneCutout: Data("cutout".utf8), source: Self.source)
        container.mainContext.insert(record)
        try container.mainContext.save()
        return record
    }

    func capture(
        studio: FakeStudio = FakeStudio(),
        drawsAs image: Data? = piece(brown),
        rejects: Bool = false,
        whileMeasuring: (@Sendable () async -> Void)? = nil
    ) -> CaptureModel {
        CaptureModel(
            processor: FakePhotoProcessor(
                hasStudioSource: true,
                rejectsStudio: rejects,
                studioImage: image,
                whileMeasuring: whileMeasuring
            ),
            tagger: FakeTagger(),
            studio: studio,
            studioConsent: ConsentBox(.allowed, studio: .allowed),
            activity: FakeAppActivity(),
            transport: RecordingTransport(body: ""),
            context: container.mainContext
        )
    }

    func onDisk(_ id: String) throws -> ItemRecord {
        try #require(try ModelContext(container).fetch(FetchDescriptor<ItemRecord>()).first { $0.itemID == id })
    }

    // MARK: - A kept studio photo

    @Test func theMeasurerFindsTheStudioPhotosColor() {
        let colors = ImagePipeline.colors(ofCutout: Self.piece(Self.brown))
        #expect(Set(colors.map(\.displayFamily)) == [.brown])
        #expect(ImagePipeline.colors(ofCutout: Data("not an image".utf8)).isEmpty)
        #expect(ImagePipeline.colors(ofCutout: Self.piece(nil)).isEmpty, "nothing on it")
    }

    @Test func aKeptStudioPhotoGivesThePieceItsColors() async throws {
        let record = try record()

        await capture().makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .done)
        #expect(Self.families(stored.colors) == [.brown])
        #expect(stored.phoneColors == Self.phoneBlue.map(StoredColor.init))
    }

    @Test func aRejectedDrawingLeavesTheColors() async throws {
        let record = try record()
        let studio = FakeStudio(verdict: .different(["color"]))

        await capture(studio: studio).makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .failed)
        #expect(stored.colors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.phoneColors == nil)
    }

    @Test func aDrawingThatCantBeCutOutLeavesTheColors() async throws {
        let record = try record()

        await capture(rejects: true).makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .failed)
        #expect(stored.colors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.phoneColors == nil)
    }

    @Test func aStudioPhotoThatMeasuresNothingLeavesTheColors() async throws {
        let record = try record()

        await capture(drawsAs: Self.piece(nil)).makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .done)
        #expect(stored.colors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.phoneColors == nil)
    }

    @Test func aDrawingForAnOlderPhotoLeavesTheColors() async throws {
        let record = try record()
        let studio = FakeStudio()
        studio.hold()
        let capture = capture(studio: studio)
        let making = Task { await capture.makeStudioPhoto(for: record) }
        await waitUntil { studio.held == 1 }

        record.startStudio(phoneCutout: Data("new cutout".utf8), source: Data("new source".utf8))
        try container.mainContext.save()
        studio.releaseAll()
        await making.value

        let stored = try onDisk(record.itemID)
        #expect(stored.studioCutout == nil)
        #expect(stored.colors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.phoneColors == nil)
    }

    @Test func aWatchJudgedByItsMetalKeepsItsColors() async throws {
        let record = try record(category: .watch, metal: .silver)

        await capture().makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .done)
        #expect(stored.colors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.phoneColors == nil)
    }

    /// Whether it's judged by its metal is asked when the drawing lands, not when it was asked for: the owner may
    /// have set the metal meanwhile.
    @Test func aWatchSetToNoMetalWhileItsDrawingWasMadeTakesItsColors() async throws {
        let record = try record(category: .watch)
        #expect(record.isJudgedByMetal, "a metal not known may be metal")
        let studio = FakeStudio()
        studio.hold()
        let capture = capture(studio: studio)
        let making = Task { await capture.makeStudioPhoto(for: record) }
        await waitUntil { studio.held == 1 }

        record.metal = .noMetal
        studio.releaseAll()
        await making.value

        let stored = try onDisk(record.itemID)
        #expect(Self.families(stored.colors) == [.brown])
        #expect(stored.phoneColors == Self.phoneBlue.map(StoredColor.init))
    }

    @Test func aSecondStudioPhotoMeasuresAgainAndKeepsThePhones() async throws {
        let record = try record()
        await capture().makeStudioPhoto(for: record)

        await capture(drawsAs: Self.piece(Self.green)).makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(Self.families(stored.colors) == [.green])
        #expect(stored.phoneColors == Self.phoneBlue.map(StoredColor.init), "the phone's, not the first studio's")
    }

    @Test func theColorsDontFollowTheSwitch() async throws {
        let record = try record()
        let capture = capture()
        await capture.makeStudioPhoto(for: record)

        capture.showStudio(false, for: record)

        #expect(Self.families(record.colors) == [.brown])
    }

    // MARK: - The editors

    @Test func theClosetEditorKeepsEditsAndTakesTheCurrentColors() async throws {
        let record = try record()
        var copy = record.item
        copy.name = "Biker jacket"

        await capture().makeStudioPhoto(for: record)
        record.applyEdits(copy)

        #expect(record.name == "Biker jacket")
        #expect(Self.families(record.colors) == [.brown])
    }

    @Test func theFilterFindsThePieceUnderItsNewColor() async throws {
        let record = try record()
        var brown = ClosetFilter()
        brown.colors = [.brown]
        let blues = ClosetFilter(colors: Set(Self.phoneBlue.map(\.displayFamily)))
        #expect(!brown.matches(record.item, brand: nil))

        await capture().makeStudioPhoto(for: record)

        #expect(brown.matches(record.item, brand: nil))
        #expect(!blues.matches(record.item, brand: nil))
    }

    @Test func insightsAreWorkedOutAgainWhenColorsChange() throws {
        let record = try record()
        let before = InsightsAnalysisKey(records: [record], wardrobe: nil)

        record.colors = [StoredColor(ItemColor(hex: "#5A3E2B"))]

        #expect(InsightsAnalysisKey(records: [record], wardrobe: nil) != before)
    }
}
