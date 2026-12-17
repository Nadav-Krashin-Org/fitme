import FitEngine
import Foundation
import Testing
@testable import FitMe

/// "See it on me" on the occasion tag's row, "Try again" on the picture, and the line about feet.
@MainActor
struct TryOnSectionTests {
    private let picture = Data([1])
    private let retry = TryOnFailure(.noConnection, now: .now, locale: .current)
    private let noRetry = TryOnFailure(.busyToday, now: .now, locale: .current)

    // MARK: See it on me

    /// "See it on me" (`SeeItOnMeButton`) is for the first try-on alone: once there's a wait, a picture or a failure,
    /// what can be done next is said under the collage, and the button is gone from the tag's row.
    @Test func theButtonShowsOnlyWhileThereIsATryOnToOffer() {
        #expect(TryOnSection.showsButton(for: .offer))
        #expect(!TryOnSection.showsButton(for: .waiting))
        #expect(!TryOnSection.showsButton(for: .picture(picture, remaining: 28)))
        #expect(!TryOnSection.showsButton(for: .failed(retry)))
        #expect(!TryOnSection.showsButton(for: .failed(noRetry)))
    }

    // MARK: Try again, on the picture

    /// No "Try again" on the picture once the month's try-ons are used: it could only fail. A kept picture has no
    /// count, and can be tried again.
    @Test func thePicturesTryAgainGoesWhenTheMonthIsUsed() {
        #expect(TryOnModel.offersTryAgain(remaining: 12))
        #expect(TryOnModel.offersTryAgain(remaining: nil))
        #expect(!TryOnModel.offersTryAgain(remaining: 0))
    }

    /// The line about feet is said wherever a try-on can be sent from: the button, the picture, a failure's card. Not
    /// during the wait, with nothing to press, or with a picture the month has no try-on left for.
    @Test func theFeetLineIsSaidWhereverATryOnCanBeSentFrom() {
        let note = { (state: TryOnModel.State, guesses: Bool) in TryOnSection.note(for: state, guessesShoes: guesses) }
        let line = "Your feet are cut off in your photo, so the shoes will be guessed."
        #expect(note(.offer, true) == line)
        #expect(note(.picture(picture, remaining: 3), true) == line)
        #expect(note(.picture(picture, remaining: nil), true) == line)
        #expect(note(.failed(retry), true) == line)
        #expect(note(.waiting, true) == nil)
        #expect(note(.failed(noRetry), true) == nil)
        #expect(note(.failed(TryOnFailure(.unchecked(remaining: 0), now: .now, locale: .current)), true) == nil)
        #expect(note(.picture(picture, remaining: 0), true) == nil)
        #expect(note(.offer, false) == nil)
        #expect(note(.picture(picture, remaining: 3), false) == nil)
    }

    /// The picture keeps its shape and never takes more than its share of the screen, however tall it is.
    @Test func thePictureFitsItsRoom() {
        let room = CGSize(width: 360, height: 560)
        #expect(TryOnPictureView.fitted(CGSize(width: 1200, height: 1600), in: room) == CGSize(width: 360, height: 480))
        #expect(TryOnPictureView.fitted(CGSize(width: 900, height: 1600), in: room) == CGSize(width: 315, height: 560))
        // Before the screen has been measured there is no room yet, and nothing is drawn at a made-up size.
        #expect(TryOnPictureView.fitted(CGSize(width: 900, height: 1600), in: .zero) == nil)
        #expect(TryOnPictureView.fitted(.zero, in: room) == nil)
    }

    // MARK: Feet cut off, and shoes in the outfit

    private func photo(of stage: TryOnModelFixture, warnedOf warnings: [BodyPhotoWarning]) throws {
        try stage.store.save(BodyPhoto.prepare(TryOnFixtures.cameraJPEG(width: 1500, height: 2000)), warnings: warnings)
    }

    @Test func withFeetCutOffAndShoesInTheOutfitTheShoesWillBeGuessed() async throws {
        let stage = try TryOnModelFixture()
        try photo(of: stage, warnedOf: [.blurry, .feetCutOff])

        let model = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))

        #expect(model.guessesShoes)
        #expect(TryOnSection.feetNote == "Your feet are cut off in your photo, so the shoes will be guessed.")
    }

    @Test func withoutShoesInTheOutfitOrWithFeetInThePhotoNothingIsGuessed() async throws {
        let stage = try TryOnModelFixture()
        try photo(of: stage, warnedOf: [.blurry])
        let whole = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))
        #expect(!whole.guessesShoes)

        try photo(of: stage, warnedOf: [.feetCutOff])
        let model = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))
        let barefoot = Outfit(items: [TryOnModelFixture.item("tee", .top), TryOnModelFixture.item("jeans", .bottom)])
        await model.show(TryOnInputs(outfit: barefoot, pictures: stage.pictures))
        #expect(!model.guessesShoes)
    }

    /// The photo was replaced by one with feet while the outfit screen was away: the line goes.
    @Test func aNewPhotoWithFeetTakesTheLineAway() async throws {
        let stage = try TryOnModelFixture()
        try photo(of: stage, warnedOf: [.feetCutOff])
        let model = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))
        #expect(model.guessesShoes)

        try photo(of: stage, warnedOf: [])
        await model.show(stage.inputs)

        #expect(!model.guessesShoes)
    }

    // MARK: Which piece the note under a picture names

    /// The check numbers the pieces in the request's order, and the note names them by the same.
    @Test func aPieceInTheNoteIsNamedByItsPlaceInTheRequest() async throws {
        let stage = try TryOnModelFixture()
        let picture = TryOnPicture(
            image: TryOnModelFixture.drawn.image,
            problems: ["piece_wrong"],
            remaining: 26,
            findings: [TryOnFinding(problem: .pieceWrong, piece: 2)]
        )
        let service = stage.service([.picture(picture)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        // The request's second piece is the jeans: what the check calls piece 2.
        #expect(try #require(await service.asked.first).request.pieces.map(\.role) == [.top, .bottom, .shoes])
        #expect(model.state == .picture(
            picture.image,
            remaining: 26,
            note: "The blue jeans didn't come out quite right. A studio photo of it can help."
        ))
    }

    /// A piece shown by its studio photo isn't sent to have one made: trying again is the advice.
    @Test func aPieceInTheNoteKnowsWhetherItShowsItsStudioPhoto() async throws {
        let stage = try TryOnModelFixture()
        let picture = TryOnPicture(
            image: TryOnModelFixture.drawn.image,
            problems: ["piece_wrong"],
            remaining: 26,
            findings: [TryOnFinding(problem: .pieceWrong, piece: 1)]
        )
        let model = await stage.model(stage.service([.picture(picture)]))
        let first = stage.outfit.wearingOrder[0]
        await model.show(TryOnInputs(outfit: stage.outfit, pictures: stage.pictures, kinds: [first.id: .studio]))

        await model.seeItOnMe()

        #expect(first.id == "tee")
        #expect(model.state == .picture(
            picture.image,
            remaining: 26,
            note: "The blue tee didn't come out quite right. Trying again may draw it better."
        ))
    }
}
