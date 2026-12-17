import CryptoKit
import FitEngine
import Foundation
import os
import Testing
@testable import FitMe

/// A try-on picture made before FitMe sent each piece's fit keeps showing on its outfit, like any kept picture, until
/// a new try-on replaces it (Nadav, 2026-12-17: "Keep showing them"; and "I dont want a note made before fit").
@MainActor
struct TryOnBeforeFitTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    /// The picture an older FitMe kept: not the one the stage draws, so the two can be told apart.
    private let before = TryOnFixtures.cameraJPEG(width: 40, height: 50)
    private let findings = [TryOnFinding(problem: .pieceWrong, piece: 1)]

    init() throws {
        stage = try TryOnModelFixture()
    }

    private static func item(_ id: String, _ category: ItemCategory, fit: Fit = .regular) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1, fit: fit)
    }

    /// The stage's outfit with the tee in `teeFit`.
    private func outfit(teeFit: Fit = .regular) -> Outfit {
        Outfit(items: [Self.item("tee", .top, fit: teeFit), Self.item("jeans", .bottom), Self.item("boots", .shoes)])
    }

    private func inputs(teeFit: Fit = .regular) -> TryOnInputs {
        TryOnInputs(outfit: outfit(teeFit: teeFit), pictures: stage.pictures)
    }

    private var name: String {
        SHA256.hash(data: Data(outfit().compositionID.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private var pictureFile: URL {
        stage.store.keptFolder.appending(path: name + ".tryon")
    }

    private var findingsFile: URL {
        stage.store.keptFolder.appending(path: name + ".findings")
    }

    private func key(teeFit: Fit = .regular) throws -> String {
        let revision = try #require(stage.store.revision)
        return TryOnKept.key(personRevision: revision, outfit: outfit(teeFit: teeFit), pictures: stage.pictures)
    }

    /// The outfit's picture as a FitMe before fits kept it: its key had no fits, and no mark.
    private func keptBeforeFit(findings: [TryOnFinding] = []) throws {
        let revision = try #require(stage.store.revision)
        let legacy = TryOnKept.legacyKey(
            personRevision: revision,
            outfit: outfit(teeFit: .oversized),
            pictures: stage.pictures
        )
        let regular = try key()
        #expect(legacy == regular, "an outfit's key before fits is its key with every piece in a regular fit")
        try FileManager.default.createDirectory(at: stage.store.keptFolder, withIntermediateDirectories: true)
        try (Data("\(legacy)\n".utf8) + before).write(to: pictureFile)
        if !findings.isEmpty {
            try (Data("\(legacy)\n".utf8) + JSONEncoder().encode(findings)).write(to: findingsFile)
        }
    }

    private func picture(_ image: Data, findings: [TryOnFinding] = []) -> TryOnModel.State {
        TryOnModel.picture(TryOnKept.Picture(image: image, findings: findings), pieces: inputs().pieceNames)
    }

    // MARK: Reading

    @Test func aPictureKeptBeforeFitsShowsOnTheOutfitWithAPieceInAnotherFit() async throws {
        try keptBeforeFit()
        let service = stage.service([.picture(drawn)])

        let model = await stage.model(service)
        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == .picture(before, remaining: nil))
        #expect(await service.asked.isEmpty)
    }

    /// A regression guard: an outfit all in a regular fit has the key it had before fits.
    @Test func aPictureKeptBeforeFitsShowsOnTheOutfitAllInARegularFit() async throws {
        try keptBeforeFit()

        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs())

        #expect(model.state == .picture(before, remaining: nil))
    }

    /// Kept from now on, a picture says it was drawn with each piece's fit: one of an outfit all in a regular fit
    /// isn't taken for one made before fits once a piece is in another fit.
    @Test func aPictureDrawnWithFitsIsNotShownForAnotherFit() async throws {
        let first = await stage.model(stage.service([.picture(drawn)]))
        await first.show(inputs())
        await first.seeItOnMe()
        #expect(first.state == .picture(drawn.image, remaining: 27))

        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == .offer)
        let revision = try #require(stage.store.revision)
        let legacy = TryOnKept.legacyKey(
            personRevision: revision,
            outfit: outfit(teeFit: .oversized),
            pictures: stage.pictures
        )
        let oversized = try key(teeFit: .oversized)
        #expect(TryOnKept(photo: stage.store).load(outfit: outfit().compositionID, key: oversized, legacyKey: legacy)
            == nil)
    }

    /// An older FitMe reads a file whose head it doesn't know as another outfit's picture: it leaves it.
    @Test func aPictureDrawnWithFitsIsMarkedSoAnOlderFitMeLeavesIt() throws {
        let revision = try #require(stage.store.revision)
        let key = try key()

        try TryOnKept(photo: stage.store)
            .save(drawn.image, outfit: outfit().compositionID, key: key, personRevision: revision)

        let stored = try Data(contentsOf: pictureFile)
        #expect(!stored.starts(with: Data("\(key)\n".utf8)))
        #expect(stored.suffix(drawn.image.count) == drawn.image)
    }

    @Test func aPictureKeptBeforeFitsShowsWithItsFindings() async throws {
        try keptBeforeFit(findings: findings)

        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == picture(before, findings: findings))
        #expect(TryOnPictureNote.text(findings, pieces: inputs().pieceNames) != nil)
    }

    /// The findings beside it are another picture's (they name another head): the picture shows with none.
    @Test func findingsUnderAnotherHeadAreNotThoseOfAPictureKeptBeforeFits() async throws {
        try keptBeforeFit()
        try (Data("fit1:\(key(teeFit: .oversized))\n".utf8) + JSONEncoder().encode(findings)).write(to: findingsFile)

        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == .picture(before, remaining: nil))
    }

    // MARK: Replacing

    /// "Try again" on it draws a new one with the fit: the old picture isn't taken for one another screen kept, and
    /// the new one takes its place.
    @Test func aNewTryOnReplacesAPictureKeptBeforeFits() async throws {
        try keptBeforeFit(findings: findings)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == picture(before, findings: findings))

        await model.seeItOnMe()

        #expect(model.state == .picture(drawn.image, remaining: 27))
        #expect(await service.asked.count == 1)
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        await reopened.show(inputs(teeFit: .oversized))
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
        await reopened.show(inputs())
        #expect(reopened.state == .offer, "the new picture is of the oversized tee only")
    }

    /// A refused Try again doesn't take away the picture it was asked over, as for one of the same pieces' pictures.
    @Test func aRefusedTryAgainKeepsAPictureKeptBeforeFits() async throws {
        try keptBeforeFit(findings: findings)
        let refused = TryOnError.rejected(
            findings: [TryOnFinding(problem: .differentPerson)],
            counted: false,
            remaining: 28
        )
        let model = await stage.model(stage.service([.failure(refused)]))
        await model.show(inputs(teeFit: .oversized))

        await model.seeItOnMe()

        // The card says what happened, as for any refused Try again; the picture is still the outfit's.
        #expect(model.failure != nil)
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        await reopened.show(inputs(teeFit: .oversized))
        #expect(reopened.state == picture(before, findings: findings))
    }

    /// A picture kept before fits that this screen never read (put there after it read the outfit) is no picture
    /// another screen kept for this try-on: "See it on me" still sends, and draws with the fit.
    @Test func aPictureKeptBeforeFitsTheScreenHasntSeenDoesntStopATryOn() async throws {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .offer)
        try keptBeforeFit()

        await model.seeItOnMe()

        #expect(await service.asked.count == 1)
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    // MARK: Fit edits

    /// With the outfit open and nothing on its way, a fit edited and edited back shows what's kept for each.
    @Test func aFitEditedWhileIdleShowsWhatsKeptForEach() async throws {
        try keptBeforeFit()
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .picture(before, remaining: nil))

        await model.show(inputs(teeFit: .slim))
        #expect(model.state == .picture(before, remaining: nil), "made before fits: shown in any fit")
        await model.show(inputs())
        #expect(model.state == .picture(before, remaining: nil))
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .picture(before, remaining: nil))
    }

    /// Drawn with fits: a fit edited while idle shows the button, and edited back, the picture.
    @Test func aFitEditedWhileIdleHidesAPictureDrawnWithFits() async {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.show(inputs())
        await model.seeItOnMe()

        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .offer)
        await model.show(inputs())
        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// The fit edited away while drawing, and back while the arriving picture's screen reads what's kept for the
    /// fit then shown: that read is dropped, and the try-on still ends on the picture of the fit shown, not the wait.
    @Test func aFitEditedBackWhileTheArrivalReadsEndsOnThePicture() async throws {
        let edited = inputs(teeFit: .oversized)
        let held = AsyncStream<Void>.makeStream()
        let letGo = AsyncStream<Void>.makeStream()
        let readsOfEdited = OSAllocatedUnfairLock(initialState: 0)
        // The second read of the edited outfit is the one the picture's arrival starts: it's held.
        let keptRead: TryOnModel.KeptRead = { inputs, photo, last in
            let read = await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
            guard inputs == edited, readsOfEdited.withLock({ count in
                count += 1
                return count
            }) == 2 else { return read }
            held.continuation.yield()
            for await _ in letGo.stream {
                break
            }
            return read
        }
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            await box.model?.show(edited)
        })
        let model = await stage.model(service, keptRead: keptRead)
        box.model = model
        defer { letGo.continuation.finish() }
        await model.show(inputs())

        let task = try #require(model.run { await $0.seeItOnMe() })
        var reading = held.stream.makeAsyncIterator()
        await reading.next()
        await model.show(inputs())
        letGo.continuation.finish()
        await task.value

        #expect(model.state == .picture(drawn.image, remaining: nil))
        #expect(await service.receipts.count == 1)
    }

    /// Drawn in one fit, edited to another while waiting, and back during the receipt: the picture, which is of the
    /// fit shown again, is shown, while the receipt goes and after. The reply's picture takes the outfit's one place,
    /// so the picture kept before fits is replaced: the first new try-on of the outfit replaces it.
    @Test func aFitEditedAwayAndBackDuringTheDrawingShowsThePicture() async throws {
        try keptBeforeFit()
        let box = TryOnModelBox()
        let reached = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let edited = inputs()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            await box.model?.show(edited)
        }, atReceipt: {
            reached.continuation.yield()
            for await _ in release.stream {
                break
            }
        })
        let model = await stage.model(service)
        box.model = model
        defer { release.continuation.finish() }
        await model.show(inputs(teeFit: .oversized))
        #expect(model.state == .picture(before, remaining: nil))

        let task = try #require(model.run { await $0.seeItOnMe() })
        var receipt = reached.stream.makeAsyncIterator()
        await receipt.next()
        #expect(!model.state.isPicture, "the oversized tee's picture isn't shown on the regular one")
        await model.show(inputs(teeFit: .oversized))

        #expect(model.state == .picture(drawn.image, remaining: nil))
        release.continuation.finish()
        await task.value
        #expect(model.state == .picture(drawn.image, remaining: nil))
        #expect(await service.receipts.count == 1)
        await model.show(inputs())
        #expect(model.state == .offer)
    }
}
