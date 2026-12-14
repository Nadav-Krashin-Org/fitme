import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// A studio photo measures the piece again, and the owner's pick of its colors stays: he picked them because a
/// measurement was wrong.
extension StudioColorTests {
    static let ownerGreen = ColorEdit.pick(main: .green, second: nil)

    @Test func aStudioPhotoKeptAfterThePickLeavesIt() async throws {
        let record = try record()
        Self.ownerGreen.save(to: record)
        try container.mainContext.save()

        await capture().makeStudioPhoto(for: record)

        let stored = try onDisk(record.itemID)
        #expect(stored.studioState == .done)
        #expect(Self.families(stored.colors) == [.brown], "the measurement is the studio photo's")
        #expect(stored.phoneColors == Self.phoneBlue.map(StoredColor.init))
        #expect(stored.ownerColors == record.ownerColors)
        #expect(Set(stored.item.colors.map(\.displayFamily)) == [.green])
    }

    @Test func theLaunchRepairLeavesThePick() async throws {
        let record = try keptBefore()
        Self.ownerGreen.save(to: record)
        try container.mainContext.save()

        await capture().repairColorsFromStudioPhotos()

        let stored = try onDisk(record.itemID)
        #expect(Self.families(stored.colors) == [.brown])
        #expect(stored.ownerColors == record.ownerColors)
        #expect(Set(stored.item.colors.map(\.displayFamily)) == [.green])
    }

    /// The studio photo is drawn of the photographed piece: its background is chosen from what was measured, not from
    /// the owner's pick. A cream piece picked as camel still needs the gray background a light piece gets.
    @Test func aStudioPhotoIsAskedForWithTheMeasuredColors() throws {
        let record = try record()
        record.colors = [StoredColor(ItemColor(hex: "#F2EBDC"))]
        ColorEdit.pick(main: .camel, second: nil).save(to: record)
        let consent = ConsentBox(.allowed, studio: .allowed)
        let maker = StudioPhotoMaker(
            renderer: FakeStudio(),
            consent: consent,
            processor: FakePhotoProcessor(),
            activity: FakeAppActivity(),
            context: container.mainContext
        )
        #expect(StudioBackground.choose(for: record.item.colors) == .white, "the pick alone would ask for white")

        let job = try #require(maker.job(for: record))

        #expect(job.attempt.background == StudioBackground.lightGray.rawValue)
    }
}
