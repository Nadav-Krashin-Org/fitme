import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// The owner's pick of a piece's colors on the item screen, for when the photo's were wrong: his brown jacket was
/// measured black, his lime trainers beige. The pick wins over every later measurement until he takes the photo's
/// colors back.
@MainActor
struct OwnerColorTests {
    let container = try! Persistence.makeInMemoryContainer()

    /// What the phone measured on the brown jacket.
    static let measuredBlack = [ItemColor(hex: "#1A1A1A")]
    static let brown = ColorEdit.pick(main: .brown, second: nil)

    func jacket() -> ItemRecord {
        let record = ItemRecord(item: Item(
            id: UUID().uuidString,
            name: "Biker jacket",
            category: .outerwear,
            colors: Self.measuredBlack,
            formality: 3,
            warmth: 3
        ))
        container.mainContext.insert(record)
        return record
    }

    static func families(_ colors: [ItemColor]) -> [ColorFamily] {
        colors.map(\.displayFamily)
    }

    // MARK: - The pick

    @Test func aPickIsTheFamiliesSwatchesWithTheirShares() {
        #expect(Self.brown == .picked([ItemColor(hex: ColorFamily.brown.swatchHex, proportion: 1)]))
        #expect(ColorEdit.pick(main: .brown, second: .white) == .picked([
            ItemColor(hex: ColorFamily.brown.swatchHex, proportion: 0.7),
            ItemColor(hex: ColorFamily.white.swatchHex, proportion: 0.3),
        ]))
        #expect(ColorEdit.pick(main: .yellow, second: .yellow) == ColorEdit.pick(main: .yellow, second: nil))
    }

    @Test func thePickIsWhatThePieceIsStyledShownAndFoundIn() {
        let record = jacket()

        ColorEdit.pick(main: .brown, second: .white).save(to: record)

        #expect(Self.families(record.item.colors) == [.brown, .white])
        #expect(record.colors == Self.measuredBlack.map(StoredColor.init), "the measurement is kept apart")
        #expect(ClosetFilter(colors: [.brown]).matches(record.item, brand: nil))
        #expect(ClosetFilter(colors: [.white]).matches(record.item, brand: nil), "the second color counts too")
        #expect(!ClosetFilter(colors: [.black]).matches(record.item, brand: nil))
        #expect(ClosetFilter.Options([(record.item, nil)]).colors == [.white, .brown])
    }

    @Test func insightsAreWorkedOutAgainWhenThePickChanges() {
        let record = jacket()
        let before = InsightsAnalysisKey(records: [record], wardrobe: nil)

        Self.brown.save(to: record)

        #expect(InsightsAnalysisKey(records: [record], wardrobe: nil) != before)
    }

    // MARK: - The picker

    /// Done saves a choice only when it differs from what the picker opened on, so opening and closing it doesn't turn
    /// the photo's colors into the owner's.
    @Test func donePicksOnlyAChangedChoice() {
        let openedOn = ItemColorPicker.Choice(main: .black, second: nil)

        #expect(ItemColorPicker.edit(for: openedOn, openedOn: openedOn) == nil)
        #expect(ItemColorPicker.edit(for: .init(main: .brown, second: nil), openedOn: openedOn) == Self.brown)
        #expect(
            ItemColorPicker.edit(for: .init(main: .black, second: .white), openedOn: openedOn)
                == ColorEdit.pick(main: .black, second: .white)
        )
        #expect(ItemColorPicker.edit(for: .init(main: nil, second: nil), openedOn: openedOn) == nil)
    }

    @Test func thePickerOpensOnTheTwoMainFamilies() {
        var item = jacket().item
        item.colors = [
            ItemColor(hex: ColorFamily.brown.swatchHex, proportion: 0.5),
            ItemColor(hex: ColorFamily.white.swatchHex, proportion: 0.25),
            ItemColor(hex: ColorFamily.red.swatchHex, proportion: 0.25),
        ]
        #expect(ItemColorPicker.Choice(item) == .init(main: .brown, second: .white))
        item.colors = []
        #expect(ItemColorPicker.Choice(item) == .init(main: nil, second: nil))
    }

    // MARK: - Saving the screen

    /// The editor's copy carries the pick as its colors; saving it must not make the pick the measurement, or "Use the
    /// photo's colors" would have nothing to go back to.
    @Test func savingEditsKeepsThePickOutOfTheMeasuredColors() {
        let record = jacket()
        Self.brown.save(to: record)
        var copy = record.item
        copy.name = "Brown biker jacket"

        record.applyEdits(copy)

        #expect(record.name == "Brown biker jacket")
        #expect(record.colors == Self.measuredBlack.map(StoredColor.init))
        #expect(Self.families(record.item.colors) == [.brown])
    }

    @Test func savingWithNothingPickedLeavesTheOwnersColors() {
        let record = jacket()
        Self.brown.save(to: record)

        ColorEdit.unchanged.save(to: record)

        #expect(Self.families(record.item.colors) == [.brown])
    }

    @Test func usingThePhotosColorsGoesBackToTheLatestMeasurement() {
        let record = jacket()
        Self.brown.save(to: record)
        // A studio photo kept after the pick: its colors are the latest measurement.
        record.takeStudioColors([ItemColor(hex: "#3F7A52")])
        #expect(Self.families(record.item.colors) == [.brown])

        ColorEdit.reset.save(to: record)

        #expect(record.ownerColors == nil)
        #expect(Self.families(record.item.colors) == [.green])
    }

    @Test func thePickerOffersThePhotosColorsOnlyOverTheOwners() {
        let record = jacket()
        #expect(!ColorEdit.unchanged.isOwnerPick(on: record))
        #expect(Self.brown.isOwnerPick(on: record))
        Self.brown.save(to: record)
        #expect(ColorEdit.unchanged.isOwnerPick(on: record))
        #expect(!ColorEdit.reset.isOwnerPick(on: record))
        #expect(Self.families(ColorEdit.reset.colors(of: record)) == [.black], "the photo's, before the save")
    }

    /// A studio photo landing while the screen is open replaces the measured colors; the pick waiting to be saved
    /// stays on screen and is saved over them.
    @Test func aPendingPickSurvivesAStudioPhotoLanding() {
        let record = jacket()
        let pending = Self.brown

        record.takeStudioColors([ItemColor(hex: "#3F7A52")])

        #expect(Self.families(pending.colors(of: record)) == [.brown])
        pending.save(to: record)
        #expect(Self.families(record.item.colors) == [.brown])
        #expect(Self.families(record.photoColors) == [.green])
        #expect(record.phoneColors == Self.measuredBlack.map(StoredColor.init))
    }

    // MARK: - A shop's photo

    static let shopPage: ProductPage = {
        let snapshot = PageSnapshot(
            url: "https://shop.example.com/p/jacket",
            title: "Jacket",
            jsonLD: [
                #"{"@type":"Product","name":"Biker jacket","brand":"Acne","image":"https://cdn.example.com/j.jpg"}"#,
            ],
            meta: [:],
            images: []
        )
        // The snapshot above has a photo, so it always parses.
        return ProductPage(snapshot: snapshot)!
    }()

    func capture(retags: Bool) -> CaptureModel {
        CaptureModel(
            processor: FakePhotoProcessor(),
            tagger: retags ? FakeTagger() : FakeTagger(error: ClaudeError.missingAPIKey),
            studio: nil,
            studioConsent: ConsentBox(.allowed),
            activity: FakeAppActivity(),
            transport: RecordingTransport(body: "product-image"),
            context: container.mainContext
        )
    }

    /// He chose the shop's photo, so its colors come with it, re-tagged or not; Undo brings his pick back.
    @Test(arguments: [true, false])
    func aShopPhotoClearsThePickAndUndoBringsItBack(retags: Bool) async throws {
        let record = jacket()
        Self.brown.save(to: record)
        let capture = capture(retags: retags)

        let change = try await capture.useProductPhoto(at: Self.shopPage.imageURLs[0], from: Self.shopPage, for: record)

        #expect((change.taggingMessage == nil) == retags)
        #expect(record.ownerColors == nil)
        #expect(record.item.colors.map(\.hex) == ["#1F2A44"], "the shop photo's, as measured")

        capture.restore(record, to: change.previous)

        #expect(Self.families(record.item.colors) == [.brown])
        #expect(record.colors == Self.measuredBlack.map(StoredColor.init), "the pick isn't put back as the measurement")
    }
}
