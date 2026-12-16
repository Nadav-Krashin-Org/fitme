import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// The look of a piece's back as it's stored and handed to the engine and the stylist: the owner's word over the
/// reading, nothing without a back photo, and never touched by what edits the front.
@MainActor
struct BackLookRecordTests {
    private let read = BackLook(pattern: .graphic, isStatement: true)
    private let said = BackLook(pattern: .solid, isStatement: false)

    private func tee(back: Data? = Data("back".utf8)) -> ItemRecord {
        let record = ItemRecord(item: Item(
            id: "t1", name: "White tee", category: .top, colors: [ItemColor(hex: "#F5F5F2")], formality: 2, warmth: 1
        ))
        record.backPhoto = back
        return record
    }

    @Test func theOwnersWordWinsOverTheReading() {
        let record = tee()
        #expect(record.item.backLook == nil)

        record.backReading = read
        #expect(record.item.backLook == read)

        record.ownerBackLook = said
        #expect(record.item.backLook == said)
        #expect(record.backReading == read)

        record.ownerBackLook = nil
        #expect(record.item.backLook == read)
    }

    @Test func eachPairIsSetAndClearedTogether() {
        let record = tee()

        record.backReading = read
        record.ownerBackLook = said
        #expect(record.backPattern == .graphic)
        #expect(record.backIsStatement == true)
        #expect(record.ownerBackPattern == .solid)
        #expect(record.ownerBackIsStatement == false)

        record.backReading = nil
        record.ownerBackLook = nil
        #expect(record.backPattern == nil)
        #expect(record.backIsStatement == nil)
        #expect(record.ownerBackPattern == nil)
        #expect(record.ownerBackIsStatement == nil)
    }

    @Test func aPieceWithNoBackPhotoHasNoBackLook() {
        let record = tee(back: nil)
        record.backReading = read
        record.ownerBackLook = said

        #expect(record.backLook == nil)
        #expect(record.item.backLook == nil)
    }

    /// The item screen saves its copy of the piece on leaving; a product photo replaces the front's tags and can be
    /// undone. None of them is about the back.
    @Test func editsToTheFrontLeaveTheBackAlone() {
        let record = tee()
        record.backPhotoRevision = "a photo"
        record.backReading = read
        record.ownerBackLook = said
        let before = record.snapshot

        // A copy made before the reading landed, saved on leaving the screen.
        var edited = record.item
        edited.backLook = nil
        edited.name = "Tee"
        edited.pattern = .stripe
        edited.isStatement = true
        record.applyEdits(edited)

        #expect(record.name == "Tee")
        #expect(record.pattern == .stripe)
        #expect(record.backReading == read)
        #expect(record.ownerBackLook == said)

        record.update(from: Item(id: "t1", name: "Shop's tee", category: .top, colors: [], formality: 2, warmth: 1))
        #expect(record.backReading == read)
        #expect(record.ownerBackLook == said)

        // A reading that landed after the snapshot isn't undone with the product photo.
        record.backReading = BackLook(pattern: .stripe, isStatement: false)
        record.restore(before)
        #expect(record.name == "White tee")
        #expect(record.backReading == BackLook(pattern: .stripe, isStatement: false))
        #expect(record.ownerBackLook == said)
        #expect(record.backPhotoRevision == "a photo")
        #expect(record.backPhoto == Data("back".utf8))
    }

    /// Reading a back never rewrites the front: a plain tee with a print on its back is still a plain tee.
    @Test func theFrontsTagsAreNotTheBacks() {
        let record = tee()
        record.backReading = read

        #expect(record.pattern == .solid)
        #expect(!record.isStatement)
        #expect(record.item.pattern == .solid)
        #expect(!record.item.isStatement)
        #expect(record.item.colors.map(\.hex) == ["#F5F5F2"])
    }

    // MARK: What the stylist is told

    @Test func theStylistIsToldTheBackThePieceGoesBy() {
        let record = tee()
        #expect(!ClaudeStylist.describe(record.item).contains("back:"))

        record.backReading = read
        #expect(ClaudeStylist.describe(record.item).hasSuffix("very light warmth, back: graphic, statement)"))

        record.ownerBackLook = said
        #expect(ClaudeStylist.describe(record.item).hasSuffix("very light warmth, back: solid)"))

        record.backPhoto = nil
        #expect(!ClaudeStylist.describe(record.item).contains("back:"))
    }

    @Test func theChatAndTheBagCheckAreToldTheSame() {
        let record = tee()
        record.backReading = read
        record.ownerBackLook = BackLook(pattern: .stripe, isStatement: true)
        let closet = [record.item]

        let chat = ClaudeStylistChat.system(
            brief: ChatBrief(
                closet: closet, preferences: StylePreferences(), temperatureFeel: .average,
                temperatureUnit: .celsius, weather: nil, today: Date(timeIntervalSince1970: 1_796_731_200)
            ),
            closet: NumberedCloset(closet)
        )
        #expect(chat.contains("\n1: " + ClaudeStylist.describe(record.item)))
        #expect(chat.contains("back: stripes, statement)"))
        #expect(!chat.contains("back: graphic"))

        let trip = TripDetails(startDate: Date(timeIntervalSince1970: 1_796_731_200), stops: [])
        let labels = ClaudeCapsuleReviewer.Labels(details: trip, closet: closet)
        let brief = ClaudeCapsuleReviewer.brief(trip, labels: labels, unit: .celsius)
        #expect(brief.contains("\nC1: " + ClaudeStylist.describe(record.item)))
        #expect(brief.contains("back: stripes, statement)"))
    }
}
