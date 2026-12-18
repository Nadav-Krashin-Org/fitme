import FitEngine
import Foundation
import SwiftData
import Testing
import UIKit
@testable import FitMe

/// An olive camp-collar shirt was measured #403F2D, just on the grey side of the neutral line, and shown as dark grey
/// though tagging named it olive. New measurements are read by the piece's name; saved ones are never re-read.
extension StudioColorTests {
    static let justGreyOlive = ItemColor(hex: "#403F2D")
    private static let oliveName = "Olive textured knit camp-collar shirt"

    private func importing(named name: String) async throws -> CaptureDraft {
        let capture = CaptureModel(
            processor: FakePhotoProcessor(colors: [Self.justGreyOlive]),
            tagger: FakeTagger(name: name),
            studio: nil,
            studioConsent: ConsentBox(.allowed, studio: .allowed),
            activity: FakeAppActivity(),
            transport: RecordingTransport(body: ""),
            context: container.mainContext
        )
        await capture.importPhotos(loaders([Data([1])]))
        return try #require(try container.mainContext.fetch(FetchDescriptor<CaptureDraft>()).first)
    }

    @Test func aNewPieceNamedOliveIsOliveThoughMeasuredJustGrey() async throws {
        let draft = try await importing(named: Self.oliveName)
        #expect(Self.families(draft.colors) == [.olive])
    }

    @Test func aNewPieceNamedOtherwiseKeepsTheMeasuredColor() async throws {
        let draft = try await importing(named: "Charcoal knit shirt")
        #expect(draft.colors == [StoredColor(Self.justGreyOlive)])
    }

    /// Tagging named it generically, and the owner wrote "olive" in Review: the name it's saved under decides.
    @Test func theNameGivenInReviewReadsANewPieceAsOlive() async throws {
        let draft = try await importing(named: "Camp-collar shirt")
        #expect(Self.families(draft.colors) == [.charcoal])
        var item = draft.proposedItem
        item.name = "Olive camp-collar shirt"

        capture().confirm(draft, as: item)

        let stored = try #require(try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(Self.families(stored.colors) == [.olive])
    }

    @Test func aStudioPhotoOfAnOlivePieceIsReadAsOlive() async throws {
        let record = try record(category: .top, name: Self.oliveName)

        await capture(drawsAs: Self.piece(Self.uiColor(Self.justGreyOlive))).makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .done)
        #expect(Self.families(stored.colors) == [.olive])
        #expect(stored.phoneColors == Self.phoneBlue.map(StoredColor.init))
    }

    /// The launch's one-time repair gives saved pieces their studio photos' colors as measured: it doesn't re-read
    /// a saved piece by its name.
    @Test func aLaunchRepairLeavesTheMeasuredGrey() async throws {
        let record = try record(category: .top, name: Self.oliveName)
        record.acceptStudio(Self.piece(Self.uiColor(Self.justGreyOlive)))
        try container.mainContext.save()

        await capture().repairColorsFromStudioPhotos()

        let stored = try onDisk(record.itemID)
        #expect(Self.families(stored.colors) == [.charcoal])
    }

    private static func uiColor(_ color: ItemColor) -> UIColor {
        let rgb = RGB(hex: color.hex) ?? RGB(r: 0, g: 0, b: 0)
        return UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
    }
}
