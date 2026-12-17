import Foundation
import Testing
@testable import FitMe

/// The picture a failed "Try again" keeps up is checked again before it's shown or redrawn: the photo it was drawn
/// from is still the one there, try-on's permission wasn't asked again meanwhile, and the page shows the very outfit
/// it was drawn from.
@MainActor
struct TryOnFailedRetryRecheckTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn
    private let second = TryOnPicture(
        image: TryOnFixtures.cameraJPEG(width: 40, height: 50),
        problems: [],
        remaining: 26
    )

    init() throws {
        stage = try TryOnModelFixture()
    }

    private var picture: TryOnModel.State {
        .picture(drawn.image, remaining: 27)
    }

    private var photoFile: URL {
        stage.store.root.appending(path: "TryOn/person.jpg")
    }

    /// A model whose first try-on drew `drawn` and whose "Try again" then found no connection, with what was under
    /// the wait each time a later try-on was sent.
    private func failedRetry(
        beforeAnswer: @escaping @Sendable (Int) async -> Void = { _ in }
    ) async -> (TryOnModel, TryOnModelBox) {
        let box = TryOnModelBox()
        let service = stage.service(
            [.picture(drawn), .failure(.noConnection), .picture(second)],
            beforeAnswer: { @MainActor asked in
                await beforeAnswer(asked)
                guard asked > 2, let model = box.model else { return }
                box.seen.append(model.redrawing ?? .offer)
            }
        )
        let model = await stage.model(service)
        box.model = model
        await model.seeItOnMe()
        await model.seeItOnMe()
        return (model, box)
    }

    // MARK: The photo

    /// A new photo kept after the failure, with the screen still open: "Try again" doesn't put the old picture under
    /// its wait.
    @Test func aPhotoReplacedAfterTheFailureIsNotRedrawn() async throws {
        let (model, box) = await failedRetry()
        #expect(model.fallback == picture)
        try stage.store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))

        await model.seeItOnMe()

        #expect(box.seen == [.offer], "the plain wait")
        #expect(model.state == .picture(second.image, remaining: 26))
    }

    /// The same once the screen reads what's kept again (coming back into view, say): the picture goes then.
    @Test func aPhotoReplacedAfterTheFailureGoesWhenTheScreenReadsAgain() async throws {
        let (model, _) = await failedRetry()
        try stage.store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))

        await model.show(stage.inputs)

        #expect(model.fallback == nil)
    }

    /// The photo went during the retry, its revision left behind by a delete that stopped half-way: a failure that
    /// isn't about the photo keeps no picture either.
    @Test func aPhotoHalfDeletedDuringTheRetryKeepsNoPicture() async {
        let file = photoFile
        let store = stage.store
        let model = await stage.model(stage.service([.picture(drawn), .failure(.noConnection)]) { asked in
            guard asked == 2 else { return }
            try? FileManager.default.removeItem(at: file)
            #expect(store.revision != nil)
        })
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.failure?.title == "No connection")
        #expect(model.fallback == nil)
    }

    /// Half-deleted after the failure: "Try again" doesn't put the picture under its wait, and there's nothing to
    /// draw from.
    @Test func aPhotoHalfDeletedAfterTheFailureIsNotRedrawn() async throws {
        let (model, _) = await failedRetry()
        try FileManager.default.removeItem(at: photoFile)

        await model.seeItOnMe()

        #expect(model.failure?.title == "No photo of you yet")
        #expect(model.fallback == nil)
    }

    // MARK: The permission

    /// Try-on turned off after the failure: "Try again" asks try-on's question, and Allow there starts the plain
    /// wait, not the old picture under it.
    @Test func allowedAgainTheOldPictureIsntRedrawn() async {
        let (model, box) = await failedRetry()
        stage.consent.answerTryOn(allowed: false)
        #expect(model.fallback == nil)

        await model.seeItOnMe()
        #expect(model.isAskingPermission)
        await model.allow()

        #expect(box.seen == [.offer], "the plain wait")
        #expect(model.state == .picture(second.image, remaining: 26))
    }

    // MARK: The page

    /// The page draws an edit before the model is told of it: the picture shows only for the outfit it was drawn
    /// from.
    @Test func thePageShowsThePictureOnlyForTheOutfitItWasDrawnFrom() async {
        let (model, _) = await failedRetry()
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)

        #expect(model.fallback(for: stage.inputs) == picture)
        #expect(model.fallback(for: TryOnInputs(outfit: stage.outfit, pictures: pictures)) == nil)
    }

    // MARK: While the photo is checked

    /// The photo is checked before the failure is shown, off the main actor, for the picture under the redraw.
    @Test func thePhotoIsCheckedForThePictureUnderTheRedraw() async throws {
        let revision = try #require(stage.store.revision)
        let asked = Box<[String]>([])
        let model = await stage.model(
            stage.service([.picture(drawn), .failure(.noConnection)]),
            checkPhoto: { @MainActor photo, revision in
                asked.value.append(revision)
                return await TryOnModel.holds(photo, revision)
            }
        )
        await model.seeItOnMe()
        #expect(asked.value.isEmpty, "See it on me has no picture under its wait")

        await model.seeItOnMe()

        #expect(asked.value == [revision])
        #expect(model.fallback == picture)
    }

    @Test func aPhotoNotFoundKeepsNoPicture() async {
        let model = await stage.model(
            stage.service([.picture(drawn), .failure(.noConnection)]),
            checkPhoto: { _, _ in false }
        )
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.failure != nil)
        #expect(model.fallback == nil)
    }

    /// A piece's new picture arrived while the photo was checked: the failure shows, the picture drawn from the old
    /// one doesn't.
    @Test func aPiecesNewPictureWhileThePhotoIsCheckedKeepsNoPicture() async {
        let box = TryOnModelBox()
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)
        let edited = TryOnInputs(outfit: stage.outfit, pictures: pictures)
        let model = await stage.model(
            stage.service([.picture(drawn), .failure(.noConnection)]),
            checkPhoto: { @MainActor photo, revision in
                if let model = box.model, model.redrawing != nil {
                    await model.show(edited)
                }
                return await TryOnModel.holds(photo, revision)
            }
        )
        box.model = model
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.inputs == edited)
        #expect(model.failure?.title == "No connection")
        #expect(model.fallback == nil)
        #expect(model.fallback(for: stage.inputs) == nil)
    }

    /// The screen closed while the photo was checked: nothing is shown on it.
    @Test func closedWhileThePhotoIsCheckedShowsNothing() async {
        let box = TryOnModelBox()
        let model = await stage.model(
            stage.service([.picture(drawn), .failure(.noConnection)]),
            checkPhoto: { @MainActor photo, revision in
                if let model = box.model, model.redrawing != nil {
                    model.close()
                }
                return await TryOnModel.holds(photo, revision)
            }
        )
        box.model = model
        await model.seeItOnMe()

        await model.seeItOnMe()

        #expect(model.state == .offer)
        #expect(model.fallback == nil)
    }
}
