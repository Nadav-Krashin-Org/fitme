import FitEngine
import Foundation
import Testing
@testable import FitMe

/// "See it on me" before anything is sent: try-on's permission, the photo of the user, and which pictures of the
/// pieces may leave the phone.
@MainActor
struct TryOnPermissionTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    // MARK: Permission

    @Test func withoutPermissionItAsksAndAllowSendsTheTryOn() async throws {
        let stage = try TryOnModelFixture(tryOn: .notAsked)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        #expect(model.isAskingPermission)
        #expect(await service.asked.isEmpty)

        await model.allow()

        #expect(!model.isAskingPermission)
        #expect(stage.box.tryOn == .allowed)
        #expect(await service.asked.count == 1)
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    @Test func notNowSendsNothing() async throws {
        let stage = try TryOnModelFixture(tryOn: .notAsked)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.seeItOnMe()

        model.decline()

        #expect(!model.isAskingPermission)
        #expect(stage.box.tryOn == .declined)
        #expect(await service.asked.isEmpty)
        #expect(model.state == .offer)
    }

    @Test func withClaudeOffAllowDoesNothing() async throws {
        let stage = try TryOnModelFixture(claude: .declined, tryOn: .notAsked)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.seeItOnMe()
        #expect(model.isAskingPermission)
        #expect(!model.canAllow)

        await model.allow()

        #expect(stage.box.tryOn == .notAsked)
        #expect(await service.asked.isEmpty)
        #expect(model.state == .offer)
    }

    /// Try-on turned off between the tap and the send: the question, and Allow goes on with the attempt it had.
    @Test func permissionWithdrawnBeforeTheSendAsksAndAllowGoesOnWithTheSameAttempt() async {
        let consent = stage.consent
        let service = stage.service([.failure(.consentNeeded), .picture(drawn)]) { asked in
            guard asked == 1 else { return }
            await consent.answerTryOn(allowed: false)
        }
        let model = await stage.model(service)

        await model.seeItOnMe()
        #expect(model.isAskingPermission)
        #expect(model.state == .offer)
        #expect(stage.box.tryOn == .declined)

        await model.allow()
        #expect(stage.box.tryOn == .allowed)

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id == asked[1].id)
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    @Test func claudeTurnedOffBeforeTheSendSaysToTurnItOnInSettings() async {
        let consent = stage.consent
        let service = stage.service([.failure(.consentNeeded)]) { _ in
            await consent.answer(allowed: false)
        }
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(!model.isAskingPermission)
        #expect(model.state == .failed(TryOnFailure(.consentNeeded, now: .now, locale: .current)))
        #expect(model.failure?.message == "Try-on needs Use AI on. Turn it on in Settings, under AI and privacy.")
        #expect(model.failure?.actions == [.openSettings])
    }

    // MARK: Not sent at all

    @Test func withoutAPhotoOfTheUserItSaysToAddOneAndSendsNothing() async throws {
        let stage = try TryOnModelFixture(photo: false)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.failure?.title == "No photo of you yet")
        #expect(model.failure?.message == "Add one in Settings, under AI and privacy.")
        #expect(model.failure?.actions == [.openSettings])
        #expect(await service.asked.isEmpty)
    }

    @Test func aPieceWithoutAPictureIsNamed() async {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        var pictures = stage.pictures
        pictures["jeans"] = nil
        await model.show(TryOnInputs(outfit: stage.outfit, pictures: pictures))

        await model.seeItOnMe()

        #expect(model.failure?.message == "The photo of the blue jeans can't be used. Make a studio photo of it first.")
        #expect(model.failure?.actions == [])
        #expect(await service.asked.isEmpty)
    }

    /// The face rule: a piece's picture that isn't the studio photo Google drew is looked at for faces on the phone,
    /// and one with a face (or that the check can't answer for) is never sent.
    @Test func aPieceWhosePictureShowsAFaceStopsTheTryOn() async throws {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        try stage.faces.refuse(#require(stage.pictures["boots"]))

        await model.seeItOnMe()

        #expect(model.failure?.message == "The photo of the blue boots can't be used. Make a studio photo of it first.")
        #expect(model.failure?.actions == [])
        #expect(await service.asked.isEmpty)
    }

    @Test func everyPictureButAStudioPhotoIsCheckedForFaces() async {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.show(TryOnInputs(outfit: stage.outfit, pictures: stage.pictures, kinds: ["jeans": .studio]))

        await model.seeItOnMe()

        #expect(Set(stage.faces.checked) == [stage.pictures["tee"], stage.pictures["boots"]])
        #expect(await service.asked.count == 1)
    }

    /// Only the cutout the closet shows is ever a piece's picture: the photo it was cut from can show its wearer.
    @Test func aPiecesOwnPhotoIsNeverItsPicture() {
        let cutout = TryOnFixtures.cutout(width: 200, height: 150)
        let studio = TryOnFixtures.cutout(width: 210, height: 150)
        let photo = TryOnFixtures.cameraJPEG(width: 300, height: 400)
        let onlyPhoto = ItemRecord(item: stage.outfit.items[0], photo: photo)
        let cutOut = ItemRecord(item: stage.outfit.items[1], photo: photo, cutout: cutout)
        let drawn = ItemRecord(item: stage.outfit.items[2], photo: photo, cutout: studio)
        drawn.studioCutout = studio
        let records = [onlyPhoto, cutOut, drawn]

        let inputs = TryOnInputs(
            outfit: stage.outfit,
            records: Dictionary(uniqueKeysWithValues: records.map { ($0.itemID, $0) })
        )

        #expect(inputs.pictures == [cutOut.itemID: cutout, drawn.itemID: studio])
        #expect(inputs.kinds == [onlyPhoto.itemID: .own, cutOut.itemID: .own, drawn.itemID: .studio])
    }

    /// Too many pieces (no outfit has that many) or too much to send: asking again would fail again.
    @Test func aRequestThatCannotBeBuiltSaysItCouldNotAndOffersNoTryAgain() {
        #expect(TryOnFailure.notStarted(TryOnRequestError.tooManyPieces(11)) == .couldNotMake(nil))
        #expect(TryOnFailure.notStarted(TryOnRequestError.tooLarge) == .couldNotMake(nil))
        #expect(TryOnFailure.couldNotMake(nil).message == "Couldn't make it this time.")
    }
}
