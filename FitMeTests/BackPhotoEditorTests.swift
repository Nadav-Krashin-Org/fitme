import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// The back photo on the item screen: a new one replaces the old only once it's ready, and a Remove (or a newer
/// photo) asked while one is being prepared wins.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackPhotoEditorTests {
    private let old = Data("the back as it was".utf8)
    private let new = Data("a new back".utf8)
    /// Held by the suite: a container let go of resets its context, and the piece with it.
    private let container = try! Persistence.makeInMemoryContainer()
    /// Shared by every item screen, as the app's is.
    private let changes = BackPhotoChanges()
    /// A kept photo is read next (`BackPhotoReadingTests`); these tests are about the photo.
    private let reader = BackPhotoReader(
        processor: FakePhotoProcessor(),
        tagger: FakeBackTagger(),
        access: .proxy
    )

    @Test func theOldPhotoStaysUntilTheNewOneIsReady() async throws {
        let record = try piece(back: old)
        let editor = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let pending = editor.replace(on: record) {
            await gate.pass()
            return new
        }
        // While the new one is being prepared, not before that has started.
        await bounded { await gate.waitForArrivals(1) }
        #expect(record.backPhoto == old)

        gate.open()
        await settled(pending)
        #expect(record.backPhoto == new)
        #expect(editor.problem == nil)
    }

    /// A library photo can take a while to load: removing the back meanwhile must not have it come back.
    @Test func aPhotoArrivingAfterARemoveDoesntBringItBack() async throws {
        let record = try piece(back: old)
        let editor = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let pending = editor.replace(on: record) {
            await gate.pass()
            return new
        }
        editor.remove(from: record)
        #expect(record.backPhoto == nil)

        gate.open()
        await settled(pending)
        #expect(record.backPhoto == nil)
    }

    /// The item screen left while a library photo loads, and the piece opened again: a Remove on the new screen wins
    /// over the photo still on its way from the old one.
    @Test func aPhotoFromAScreenLeftDoesntOutliveARemoveOnTheNextOne() async throws {
        let record = try piece(back: old)
        let left = BackPhotoEditor(changes: changes, reader: reader)
        let reopened = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let pending = left.replace(on: record) {
            await gate.pass()
            return new
        }
        await bounded { await gate.waitForArrivals(1) }
        reopened.remove(from: record)
        gate.open()
        await settled(pending)

        #expect(record.backPhoto == nil)
    }

    /// The same, with a photo picked on the new screen: the one it shows is the one kept.
    @Test func aPhotoFromAScreenLeftDoesntReplaceOnePickedOnTheNextOne() async throws {
        let record = try piece(back: nil)
        let left = BackPhotoEditor(changes: changes, reader: reader)
        let reopened = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let pending = left.replace(on: record) {
            await gate.pass()
            return old
        }
        await bounded { await gate.waitForArrivals(1) }
        await settled(reopened.replace(on: record) { new })
        gate.open()
        await settled(pending)

        #expect(record.backPhoto == new)
    }

    /// A change to one piece leaves a photo on its way to another alone.
    @Test func aChangeToAnotherPieceDoesntDropThisOnesPhoto() async throws {
        let record = try piece(back: nil)
        let other = try piece(back: old, id: "t1")
        let gate = Gate()

        let pending = BackPhotoEditor(changes: changes, reader: reader).replace(on: record) {
            await gate.pass()
            return new
        }
        await bounded { await gate.waitForArrivals(1) }
        BackPhotoEditor(changes: changes, reader: reader).remove(from: other)
        gate.open()
        await settled(pending)

        #expect(record.backPhoto == new)
        #expect(other.backPhoto == nil)
    }

    @Test func aNewerPhotoWinsOverASlowerEarlierOne() async throws {
        let record = try piece(back: nil)
        let editor = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let slow = editor.replace(on: record) {
            await gate.pass()
            return old
        }
        await settled(editor.replace(on: record) { new })
        gate.open()
        await settled(slow)

        #expect(record.backPhoto == new)
    }

    @Test func aPhotoThatCantBeUsedSaysSoAndKeepsTheOldOne() async throws {
        let record = try piece(back: old)
        let editor = BackPhotoEditor(changes: changes, reader: reader)

        await settled(editor.replace(on: record) { throw ImagePipelineError.unreadableImage })

        #expect(editor.problem == .unusable)
        #expect(record.backPhoto == old)
    }

    /// Kept at once, not when the item screen is left: it's on disk for the next launch.
    @Test func theBackIsSavedRightAway() async throws {
        let record = try piece(back: nil)
        let editor = BackPhotoEditor(changes: changes, reader: reader)

        await settled(editor.replace(on: record) { new })

        #expect(!container.mainContext.hasChanges)
        let saved = try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).first
        #expect(saved?.backPhoto == new)
    }

    /// A piece deleted while its photo was being prepared gets nothing, and nothing goes wrong.
    @Test func aPieceDeletedMeanwhileIsLeftAlone() async throws {
        let record = try piece(back: nil)
        let editor = BackPhotoEditor(changes: changes, reader: reader)
        let gate = Gate()

        let pending = editor.replace(on: record) {
            await gate.pass()
            return new
        }
        container.mainContext.delete(record)
        try container.mainContext.save()
        gate.open()
        await settled(pending)

        #expect(editor.problem == nil)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ItemRecord>()) == 0)
    }

    private func piece(back: Data?, id: String = "j1") throws -> ItemRecord {
        let item = Item(id: id, name: "Shirt jacket", category: .outerwear, colors: [], formality: 3, warmth: 3)
        let record = ItemRecord(item: item)
        record.backPhoto = back
        container.mainContext.insert(record)
        try container.mainContext.save()
        return record
    }
}

/// The back photo's picture on the item screen is decoded once and kept: a new photo must not show the old one.
struct BackPhotoThumbnailTests {
    private let item = Item(id: "j1", name: "Shirt jacket", category: .outerwear, colors: [], formality: 3, warmth: 3)

    /// A replacement can be exactly as long as the photo it replaces.
    @Test func aReplacementOfTheSameSizeIsKeptApart() {
        let before = Data("the back, first photo".utf8)
        let after = Data("the back, second shot".utf8)
        #expect(before.count == after.count)

        #expect(BackPhotoImage.cacheKey(for: before, of: item) != BackPhotoImage.cacheKey(for: after, of: item))
    }

    @Test func theSamePhotoIsFoundAgain() {
        let photo = Data("the back".utf8)
        #expect(BackPhotoImage.cacheKey(for: photo, of: item) == BackPhotoImage.cacheKey(for: Data(photo), of: item))
    }

    /// Two pieces can have byte-for-byte the same back photo (one shot used twice); each is its own entry.
    @Test func twoPiecesWithTheSamePhotoAreKeptApart() {
        let photo = Data("the back".utf8)
        let other = Item(id: "t1", name: "Tee", category: .top, colors: [], formality: 2, warmth: 2)
        #expect(BackPhotoImage.cacheKey(for: photo, of: item) != BackPhotoImage.cacheKey(for: photo, of: other))
    }
}
