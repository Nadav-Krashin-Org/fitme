import CryptoKit
import FitEngine
import Foundation
import Testing
@testable import FitMe

/// A "Try again" on a picture that ends in a failure keeps the picture up, with the failure's line under it (Nadav,
/// 2026-12-17: "Keep the old picture"). Only a picture drawn from exactly what's on screen, of the photo there is now,
/// with try-on still allowed: anything else, and the failure's card as before.
@MainActor
struct TryOnFailedRetryTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    private let second = TryOnPicture(
        image: TryOnFixtures.cameraJPEG(width: 40, height: 50),
        problems: [],
        remaining: 26
    )
    private let refusal = TryOnError.rejected(
        findings: [TryOnFinding(problem: .notATryOn)],
        counted: false,
        remaining: 27
    )

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// The model's clock: the month a used month's line names is the same in the test as on the screen.
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private var picture: TryOnModel.State {
        .picture(drawn.image, remaining: 27)
    }

    private static func item(_ id: String, _ category: ItemCategory, fit: Fit = .regular) -> Item {
        Item(id: id, name: "Blue \(id)", category: category, colors: [], formality: 2, warmth: 1, fit: fit)
    }

    private func inputs(teeFit: Fit = .regular, pictures: [String: Data]? = nil) -> TryOnInputs {
        TryOnInputs(
            outfit: Outfit(items: [
                Self.item("tee", .top, fit: teeFit), Self.item("jeans", .bottom), Self.item("boots", .shoes),
            ]),
            pictures: pictures ?? stage.pictures
        )
    }

    /// A model whose first try-on drew `drawn`, then a "Try again" answered with `retry`.
    private func retried(
        _ retry: TryOnError,
        beforeAnswer: @escaping @Sendable (Int) async -> Void = { _ in }
    ) async -> TryOnModel {
        let service = stage.service([.picture(drawn), .failure(retry)], beforeAnswer: beforeAnswer)
        let model = await stage.model(service, now: Self.now)
        await model.seeItOnMe()
        #expect(model.state == picture)
        await model.seeItOnMe()
        return model
    }

    // MARK: Kept

    @Test(arguments: [
        TryOnError.noConnection, .unchecked(remaining: 26), .noPicture, .gone, .unreadable, .busyToday, .paused,
        .failed(status: 500, type: nil), .failed(status: 413, type: nil), .monthUsed,
    ])
    func aFailedRetryKeepsThePictureItBeganFrom(_ error: TryOnError) async {
        let model = await retried(error)

        #expect(model.failure == TryOnFailure(error, now: Self.now, locale: Locale(identifier: "en_GB")))
        #expect(model.fallback == picture)
        #expect(model.redrawing == nil)
    }

    @Test func aRefusedRetryKeepsThePicture() async {
        let model = await retried(refusal)

        #expect(model.failure?.title == "Not shown")
        #expect(model.fallback == picture)
    }

    @Test func aRetryStillBeingMadeAfterEveryAskKeepsThePicture() async {
        let model = await retried(.stillMaking)

        #expect(model.failure == .couldNotMake(.tryAgain))
        #expect(model.fallback == picture)
    }

    /// A piece's picture can't be sent this time (the face check now finds a face in it): the picture stays.
    @Test func aRetryThatCantBeSentKeepsThePicture() async throws {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.seeItOnMe()
        try stage.faces.refuse(#require(stage.pictures["tee"]))

        await model.seeItOnMe()

        #expect(model.failure?.title == "A piece can't be sent")
        #expect(model.fallback == picture)
    }

    @Test func seeItOnMeFailingHasNoPictureToKeep() async {
        let model = await stage.model(stage.service([.failure(.noConnection)]))

        await model.seeItOnMe()

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    /// "Try again" on the kept picture: it's under the wait again, and a second failure keeps it again; a new picture
    /// takes its place.
    @Test func tryAgainFromTheKeptPictureRedrawsIt() async {
        let box = TryOnModelBox()
        let service = stage.service(
            [.picture(drawn), .failure(.noConnection), .failure(.busyToday), .picture(second)],
            beforeAnswer: { @MainActor asked in
                guard asked > 2, let model = box.model else { return }
                box.seen.append(model.redrawing ?? .offer)
            }
        )
        let model = await stage.model(service)
        box.model = model
        await model.seeItOnMe()
        await model.seeItOnMe()
        #expect(model.fallback == picture)

        await model.seeItOnMe()
        #expect(model.failure?.title == "Busy today")
        #expect(model.fallback == picture)

        await model.seeItOnMe()
        #expect(box.seen == [picture, picture])
        #expect(model.state == .picture(second.image, remaining: 26))
        #expect(model.fallback == nil)
    }

    // MARK: Not kept

    @Test(arguments: [TryOnError.unavailable, .photoChanged, .photoLocked])
    func aRetryEndingInAnAccessFailureKeepsNoPicture(_ error: TryOnError) async {
        let model = await retried(error)

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    @Test func aRetryEndingWithUseAIOffKeepsNoPicture() async {
        let consent = stage.consent
        let model = await retried(.consentNeeded) { asked in
            guard asked == 2 else { return }
            await consent.answer(allowed: false)
        }

        #expect(model.failure?.title == "Use AI is off")
        #expect(model.fallback == nil)
    }

    /// Try-on turned off in Settings while the retry waited, whatever it then ends in.
    @Test func tryOnTurnedOffDuringTheRetryKeepsNoPicture() async {
        let consent = stage.consent
        let model = await retried(.noConnection) { asked in
            guard asked == 2 else { return }
            await consent.answerTryOn(allowed: false)
        }

        #expect(model.failure?.title == "No connection")
        #expect(model.fallback == nil)
    }

    @Test func thePhotoDeletedDuringTheRetryKeepsNoPicture() async {
        let store = stage.store
        let model = await retried(.noConnection) { asked in
            guard asked == 2 else { return }
            try? store.delete()
        }

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    @Test func thePhotoReplacedDuringTheRetryKeepsNoPicture() async {
        let store = stage.store
        let model = await retried(.noConnection) { asked in
            guard asked == 2 else { return }
            _ = try? store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))
        }

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    @Test func noPhotoOfTheUserWhenTheRetryStartsKeepsNoPicture() async throws {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.seeItOnMe()
        try stage.store.delete()

        await model.seeItOnMe()

        #expect(model.failure?.title == "No photo of you yet")
        #expect(model.fallback == nil)
    }

    /// A delete that stopped half-way left the photo's revision and took the photo: there's nothing to draw from, and
    /// the picture doesn't stay.
    @Test func aPhotoHalfDeletedWhenTheRetryStartsKeepsNoPicture() async throws {
        let model = await stage.model(stage.service([.picture(drawn)]))
        await model.seeItOnMe()
        try FileManager.default.removeItem(at: stage.store.root.appending(path: "TryOn/person.jpg"))
        #expect(stage.store.revision != nil)

        await model.seeItOnMe()

        #expect(model.failure?.title == "No photo of you yet")
        #expect(model.fallback == nil)
    }

    /// A piece's new picture arrived while the retry waited: the old picture isn't of what's on screen.
    @Test func aPiecesNewPictureDuringTheRetryKeepsNoPicture() async {
        let box = TryOnModelBox()
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)
        let edited = inputs(pictures: pictures)
        let service = stage.service([.picture(drawn), .failure(.noConnection)], beforeAnswer: { @MainActor asked in
            guard asked == 2, let model = box.model else { return }
            await model.show(edited)
            #expect(model.redrawing == picture, "the same pieces, worn the same way")
        })
        let model = await stage.model(service)
        box.model = model
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    /// A picture kept before fits isn't known to be of the fits on screen: it never stays over a failure.
    @Test func aPictureFromBeforeFitsIsNotKept() async throws {
        let revision = try #require(stage.store.revision)
        let oversized = inputs(teeFit: .oversized)
        let legacy = TryOnKept.legacyKey(personRevision: revision, outfit: oversized.outfit, pictures: stage.pictures)
        let name = SHA256.hash(data: Data(oversized.outfit.compositionID.utf8))
            .map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: stage.store.keptFolder, withIntermediateDirectories: true)
        try (Data("\(legacy)\n".utf8) + second.image).write(to: stage.store.keptFolder.appending(path: name + ".tryon"))
        let model = await stage.model(stage.service([.failure(.noConnection)]))
        await model.show(oversized)
        #expect(model.state == .picture(second.image, remaining: nil))

        await model.seeItOnMe()

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    /// A picture kept with fits, opened again, is kept over a failure like one just drawn.
    @Test func aKeptPictureDrawnWithFitsIsKept() async {
        let first = await stage.model(stage.service([.picture(drawn)]))
        await first.seeItOnMe()
        first.close()
        let model = await stage.model(stage.service([.failure(.noConnection)]))
        #expect(model.state == .picture(drawn.image, remaining: nil))

        await model.seeItOnMe()

        #expect(model.fallback == .picture(drawn.image, remaining: nil))
    }

    // MARK: Gone again

    @Test func aFitEditedAwayAndBackLeavesTheFailuresCard() async {
        let model = await retried(.noConnection)
        #expect(model.fallback == picture)

        await model.show(inputs(teeFit: .oversized))
        #expect(model.fallback == nil)
        await model.show(inputs())

        #expect(model.fallback == nil)
    }

    /// The same while the edit's read of what's kept is still on its way: the picture goes at once, and isn't back
    /// when the fit is edited back before that read ends.
    @Test func aFitEditedAwayAndBackBeforeItsReadEndsLeavesTheFailuresCard() async {
        let edited = inputs(teeFit: .oversized)
        let held = AsyncStream<Void>.makeStream()
        let letGo = AsyncStream<Void>.makeStream()
        let keptRead: TryOnModel.KeptRead = { inputs, photo, last in
            let read = await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
            guard inputs == edited else { return read }
            held.continuation.yield()
            for await _ in letGo.stream {
                break
            }
            return read
        }
        let service = stage.service([.picture(drawn), .failure(.noConnection)])
        let model = await stage.model(service, keptRead: keptRead, now: Self.now)
        defer { letGo.continuation.finish() }
        await model.seeItOnMe()
        await model.seeItOnMe()
        #expect(model.fallback == picture)

        let reading = Task { await model.show(edited) }
        var reads = held.stream.makeAsyncIterator()
        await reads.next()
        #expect(model.fallback == nil, "gone before the edit's read ends")
        await model.show(inputs())
        #expect(model.failure != nil)
        #expect(model.fallback == nil)
        letGo.continuation.finish()
        await reading.value

        #expect(model.fallback == nil)
    }

    @Test func closingTheScreenLetsThePictureGo() async {
        let model = await retried(.noConnection)

        model.close()

        #expect(model.fallback == nil)
    }

    @Test func anotherScreensTryOnLetsThePictureGo() async {
        let model = await retried(.noConnection)
        #expect(stage.inFlight.reserve(stage.outfit.compositionID))
        defer { stage.inFlight.release(stage.outfit.compositionID) }

        await model.show(stage.inputs)

        #expect(model.state == .waiting)
        #expect(model.fallback == nil)
    }

    @Test func useAITurnedOffAfterwardsLetsThePictureGo() async {
        let model = await retried(.noConnection)

        stage.consent.answer(allowed: false)

        #expect(model.fallback == nil)
    }
}
