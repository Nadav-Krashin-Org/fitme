import FitEngine
import Foundation
import Testing
@testable import FitMe

/// The pinned button, the two looks of a try-on's picture, and the line about feet above the button.
@MainActor
struct TryOnBarTests {
    private let picture = Data([1])
    private let retry = TryOnFailure(.noConnection, now: .now, locale: .current)
    private let noRetry = TryOnFailure(.busyToday, now: .now, locale: .current)

    // MARK: The pinned button

    @Test(arguments: [TryOnStyle.a, .b])
    func theButtonOffersATryOnAndThenAnother(style: TryOnStyle) {
        #expect(TryOnBar.title(for: .offer, style: style) == "See it on me")
        #expect(TryOnBar.title(for: .failed(retry), style: style) == "Try again")
    }

    /// Nothing to press while a try-on is on its way, or when trying again would end the same.
    @Test(arguments: [TryOnStyle.a, .b])
    func thereIsNoButtonDuringTheWaitOrWhenTryingAgainWouldNotHelp(style: TryOnStyle) {
        #expect(TryOnBar.title(for: .waiting, style: style) == nil)
        #expect(TryOnBar.title(for: .failed(noRetry), style: style) == nil)
    }

    /// In the first look the count is a badge on the picture; in the second the picture has no room for one, so the
    /// button says it.
    @Test func withAPictureTheSecondLooksButtonSaysWhatIsLeft() {
        #expect(TryOnBar.title(for: .picture(picture, remaining: 28), style: .a) == "Try again")
        #expect(TryOnBar.title(for: .picture(picture, remaining: 28), style: .b) == "Try again · 28 left")
        #expect(TryOnBar.title(for: .picture(picture, remaining: nil), style: .b) == "Try again")
    }

    /// The line about feet is over every button that sends a try-on, "Try again" as much as "See it on me", and
    /// nowhere without a button.
    @Test(arguments: [TryOnStyle.a, .b])
    func theFeetLineIsOverEveryButtonThatSendsATryOn(style: TryOnStyle) {
        let note = { (state: TryOnModel.State, guesses: Bool) in
            TryOnBar.note(for: state, style: style, guessesShoes: guesses)
        }
        let line = "Your feet are cut off in your photo, so the shoes will be guessed."
        #expect(note(.offer, true) == line)
        #expect(note(.picture(picture, remaining: 3), true) == line)
        #expect(note(.failed(retry), true) == line)
        #expect(note(.waiting, true) == nil)
        #expect(note(.failed(noRetry), true) == nil)
        #expect(note(.offer, false) == nil)
        #expect(note(.picture(picture, remaining: 3), false) == nil)
    }

    // MARK: "Outfit | On me"

    @Test func onMeIsOfferedOnceThereIsATryOnToShow() {
        typealias OnMe = TryOnOnMe<Never>
        #expect(!OnMe.offers(.offer))
        #expect(OnMe.offers(.waiting))
        #expect(OnMe.offers(.picture(picture, remaining: nil)))
        #expect(!OnMe.offers(.failed(retry)))
    }

    /// Asking for a try-on turns to "On me", where its wait and then its picture show; a failure turns back to the
    /// outfit. A picture arriving leaves the switch alone: kept from before, the outfit stays up.
    @Test func askingTurnsToOnMeAndAFailureTurnsBack() {
        typealias OnMe = TryOnOnMe<Never>
        #expect(OnMe.turns(to: .waiting) == true)
        #expect(OnMe.turns(to: .picture(picture, remaining: 3)) == nil)
        #expect(OnMe.turns(to: .failed(retry)) == false)
        #expect(OnMe.turns(to: .offer) == false)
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

    // MARK: The stage

    @Test func theStagesLookIsReadFromTheLaunchArguments() {
        #expect(ScreenshotTryOn.style(in: ["FitMe", "-FitMeScreenshots", "-FitMeTryOnStyle", "b"]) == .b)
        #expect(ScreenshotTryOn.style(in: ["FitMe", "-FitMeTryOnStyle", "a"]) == .a)
        #expect(ScreenshotTryOn.style(in: ["FitMe", "-FitMeScreenshots"]) == .a)
        #expect(ScreenshotTryOn.style(in: ["FitMe", "-FitMeTryOnStyle", "c"]) == .a)
        #expect(ScreenshotTryOn.style(in: ["FitMe", "-FitMeTryOnStyle"]) == .a)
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
        #expect(TryOnBar.feetNote == "Your feet are cut off in your photo, so the shoes will be guessed.")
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

    // MARK: Which piece a refusal names

    /// The check numbers the pieces in the request's order, and the screen names them by the same.
    @Test func aRefusedPieceIsNamedByItsPlaceInTheRequest() async throws {
        let stage = try TryOnModelFixture()
        let refusal = TryOnError.rejected(
            findings: [TryOnFinding(problem: .pieceMissing, piece: 2)],
            counted: false,
            remaining: 26
        )
        let service = stage.service([.failure(refusal)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        // The request's second piece is the jeans: what the check calls piece 2.
        #expect(try #require(await service.asked.first).request.pieces.map(\.role) == [.top, .bottom, .shoes])
        #expect(model.failure?.message ==
            "Google left out the blue jeans, so FitMe didn't show it. Try again. This one didn't count.")
        #expect(model.failure?.remaining == 26)
    }

    /// A piece shown by its studio photo isn't sent to have one made.
    @Test func aRefusedPieceKnowsWhetherItShowsItsStudioPhoto() async throws {
        let stage = try TryOnModelFixture()
        let refusal = TryOnError.rejected(findings: [TryOnFinding(problem: .pieceWrong, piece: 1)], remaining: 26)
        let model = await stage.model(stage.service([.failure(refusal)]))
        let first = stage.outfit.wearingOrder[0]
        await model.show(TryOnInputs(outfit: stage.outfit, pictures: stage.pictures, studio: [first.id]))

        await model.seeItOnMe()

        #expect(first.id == "tee")
        #expect(model.failure?.message == "Google drew the blue tee wrong, so FitMe didn't show it. " +
            "Prints and logos are the hardest to draw. Try again.")
    }
}
