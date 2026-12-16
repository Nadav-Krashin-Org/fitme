import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// A back photo is read once it's stored, and the reading is kept only on the photo it was made from.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackPhotoReadingTests {
    typealias Fixture = BackPhotoReadingFixture
    private let fixture = Fixture()

    @Test func aNewBackPhotoIsReadAndCountsInOutfits() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger()

        await settled(fixture.editor(fixture.reader(tagger)).replace(on: record) { Fixture.new })

        #expect(record.backReading == FakeBackTagger.first)
        #expect(record.item.backLook == FakeBackTagger.first)
        #expect(tagger.calls == 1)
        // Saved at once, like the photo.
        #expect(!fixture.context.hasChanges)
        // The front's own tags are as they were.
        #expect(record.pattern == .solid)
        #expect(!record.isStatement)
    }

    /// The reading would be of a photo the piece doesn't have.
    @Test func aPhotoThatCouldntBeStoredIsNotRead() async throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.second
        record.ownerBackLook = BackLook(pattern: .check, isStatement: false)
        let tagger = FakeBackTagger()
        let editor = fixture.editor(fixture.reader(tagger)) { _ in throw SaveFailed() }

        await settled(editor.replace(on: record) { Fixture.new })

        #expect(tagger.calls == 0)
        #expect(editor.problem == .notStored)
        // Everything the store touched is as it was, not only the photo.
        #expect(record.backPhoto == Fixture.old)
        #expect(record.backPhotoRevision == "the first photo")
        #expect(record.backReading == FakeBackTagger.second)
        #expect(record.ownerBackLook == BackLook(pattern: .check, isStatement: false))
    }

    @Test func aRemoveThatCouldntBeStoredLeavesThePieceAsItWas() throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.second
        record.ownerBackLook = BackLook(pattern: .check, isStatement: true)
        let editor = fixture.editor(fixture.reader()) { _ in throw SaveFailed() }

        editor.remove(from: record)

        #expect(editor.problem == .notStored)
        #expect(record.backPhoto == Fixture.old)
        #expect(record.backPhotoRevision == "the first photo")
        #expect(record.backReading == FakeBackTagger.second)
        #expect(record.ownerBackLook == BackLook(pattern: .check, isStatement: true))
    }

    @Test func aReadingThatLandsAfterARemoveIsDropped() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger(gate: Gate())
        let editor = fixture.editor(fixture.reader(tagger))

        let pending = editor.replace(on: record) { Fixture.new }
        await bounded { await tagger.gate?.waitForArrivals(1) }
        editor.remove(from: record)
        tagger.gate?.open()
        await settled(pending)

        #expect(record.backPhoto == nil)
        #expect(record.backPhotoRevision == nil)
        #expect(record.backReading == nil)
        #expect(record.item.backLook == nil)
    }

    /// Removed while the phone was still picking the piece out of it: a photo the owner took back is not sent.
    @Test func aPhotoRemovedWhileItIsPreparedIsNotSent() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger()
        let preparing = Gate()
        let editor = fixture.editor(fixture.reader(tagger, processing: preparing))

        let pending = editor.replace(on: record) { Fixture.new }
        await bounded { await preparing.waitForArrivals(1) }
        editor.remove(from: record)
        preparing.open()
        await settled(pending)

        #expect(tagger.calls == 0)
        #expect(record.backPhoto == nil)
        #expect(record.backReading == nil)
    }

    /// The first photo's reading says nothing about the second, and here it lands last: the second's is kept.
    @Test func aReadingOfAPhotoSinceReplacedIsDropped() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger(gate: Gate(), laterGate: Gate())
        let editor = fixture.editor(fixture.reader(tagger))

        let first = editor.replace(on: record) { Fixture.old }
        await bounded { await tagger.gate?.waitForArrivals(1) }
        let second = editor.replace(on: record) { Fixture.new }
        tagger.laterGate?.open()
        await settled(second)
        #expect(record.backReading == FakeBackTagger.second)
        tagger.gate?.open()
        await settled(first)

        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == FakeBackTagger.second)
    }

    @Test func aReadingOfAPieceDeletedMeanwhileIsDropped() async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger(gate: Gate())
        let reader = fixture.reader(tagger)

        let pending = fixture.editor(reader).replace(on: record) { Fixture.new }
        await bounded { await tagger.gate?.waitForArrivals(1) }
        fixture.context.delete(record)
        try fixture.context.save()
        tagger.gate?.open()
        await settled(pending)

        #expect(try fixture.context.fetchCount(FetchDescriptor<ItemRecord>()) == 0)
        #expect(!fixture.context.hasChanges)
    }

    /// The piece open on two screens, or "Read the back" tapped twice: one photo is read once.
    @Test func aPhotoBeingReadIsNotReadAgainMeanwhile() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let tagger = FakeBackTagger(gate: Gate())
        let reader = fixture.reader(tagger)

        let reading = try #require(reader.read(record))
        await bounded { await tagger.gate?.waitForArrivals(1) }
        #expect(reader.isReading(record))
        #expect(reader.read(record) == reading)
        tagger.gate?.open()
        await settled(reading)

        #expect(tagger.calls == 1)
        #expect(!reader.isReading(record))
        #expect(record.backReading == FakeBackTagger.first)
        // Once it's done, asking again reads again.
        await settled(reader.read(record))
        #expect(tagger.calls == 2)
    }

    @Test func aPieceWithNoBackPhotoHasNothingToRead() throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger()

        #expect(fixture.reader(tagger).read(record) == nil)
        #expect(tagger.calls == 0)
    }

    // MARK: What the owner said

    /// What he said is about the piece, not about one photo of it.
    @Test func whatTheOwnerSaidOutlivesANewPhotoAndGoesWithTheBack() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let said = BackLook(pattern: .check, isStatement: false)
        record.ownerBackLook = said
        let editor = fixture.editor(fixture.reader())

        await settled(editor.replace(on: record) { Fixture.new })

        #expect(record.ownerBackLook == said)
        #expect(record.backReading == FakeBackTagger.first)
        #expect(record.item.backLook == said)

        editor.remove(from: record)

        // As before the piece had a back photo.
        #expect(record.backPhoto == nil)
        #expect(record.backPhotoRevision == nil)
        #expect(record.backPattern == nil)
        #expect(record.backIsStatement == nil)
        #expect(record.ownerBackPattern == nil)
        #expect(record.ownerBackIsStatement == nil)
        #expect(record.item.backLook == nil)
    }

    /// A new photo starts unread: the old one's reading isn't shown for it while it's being read.
    @Test func aNewPhotoStartsUnread() async throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.second
        let tagger = FakeBackTagger(gate: Gate())

        let pending = fixture.editor(fixture.reader(tagger)).replace(on: record) { Fixture.new }
        await bounded { await tagger.gate?.waitForArrivals(1) }

        #expect(record.backPhoto == Fixture.new)
        #expect(record.backPhotoRevision != "the first photo")
        #expect(record.backReading == nil)
        tagger.gate?.open()
        await settled(pending)
        #expect(record.backReading == FakeBackTagger.first)
    }

    @Test func theItemScreensRowsSetBothFieldsAndGoBackToTheReading() throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.first
        let reader = fixture.reader()
        func rows() throws -> BackLookEdit {
            try #require(BackLookEdit(record: record, reader: reader))
        }
        #expect(try !rows().isOwners)
        #expect(try rows().offer == nil, "read, and nothing of the owner's to go back from")

        try rows().set(BackLook(pattern: .solid, isStatement: false))

        #expect(record.ownerBackPattern == .solid)
        #expect(record.ownerBackIsStatement == false)
        #expect(record.backReading == FakeBackTagger.first)
        let edit = try rows()
        #expect(edit.isOwners)
        #expect(edit.look == BackLook(pattern: .solid, isStatement: false))
        #expect(edit.offer == .usePhotoReading)

        edit.usePhotoReading()

        #expect(record.ownerBackLook == nil)
        #expect(try rows().look == FakeBackTagger.first)
        #expect(record.item.backLook == FakeBackTagger.first)
    }

    // MARK: When it can't be read

    /// The photo is kept, the screen says why it isn't read, and asking again once it can be reads it.
    @Test func aReadingThatFailsLeavesThePhotoNotReadWithTheReason() async throws {
        let record = try fixture.piece(back: nil)
        let offline = fixture.reader(FakeBackTagger(error: URLError(.notConnectedToInternet)))

        await settled(fixture.editor(offline).replace(on: record) { Fixture.new })

        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == nil)
        let edit = try #require(BackLookEdit(record: record, reader: offline))
        #expect(edit.look == nil)
        #expect(!edit.isReading)
        #expect(edit.problem == "Couldn't reach Claude. Check your connection, then try again.")
    }

    @Test func readTheBackReadsAPhotoKeptBeforeBacksWereRead() async throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backPhotoRevision = nil
        let reader = fixture.reader()

        try #require(BackLookEdit(record: record, reader: reader)).read()
        #expect(BackLookEdit(record: record, reader: reader)?.isReading == true)
        // The reading the row started.
        await settled(reader.read(record))

        #expect(record.backReading == FakeBackTagger.first)
        #expect(BackLookEdit(record: record, reader: reader)?.isReading == false)
    }

    @Test func aNewPhotoForgetsWhyTheOldOneWasntRead() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let reader = fixture.reader(hasCutout: false)
        await settled(reader.read(record))
        #expect(reader.problem(for: record) != nil)

        fixture.editor(reader).remove(from: record)

        #expect(reader.problem(for: record) == nil)
    }
}
