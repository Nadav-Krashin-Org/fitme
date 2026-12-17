import FitEngine
import Foundation
import Testing
@testable import FitMe

/// "See it on me": what's asked, what's asked again and with which attempt, and what the screen says.
@MainActor
struct TryOnModelTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    // MARK: A picture

    @Test func aPictureIsKeptThenTheReceiptSentThenShownWithItsCount() async {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        #expect(model.state == .offer)

        await model.seeItOnMe()

        #expect(model.state == .picture(drawn.image, remaining: 27))
        let asked = await service.asked
        #expect(asked.count == 1)
        #expect(await service.receipts == [asked[0].id])
        #expect(await service.keptAtReceipt.count == 1)
        #expect(asked[0].request.personRevision == stage.store.revision)
        #expect(asked[0].request.pieces.map(\.role) == [.top, .bottom, .shoes])
    }

    /// Kept, then shown, then the proxy told: the picture never waits on the receipt, and the receipt never goes
    /// before the picture is on disk. An older picture of the outfit on disk isn't mistaken for the new one.
    @Test func theNewPictureIsOnDiskAndOnScreenWhenTheReceiptGoes() async {
        let second = TryOnPicture(image: TryOnFixtures.cameraJPEG(width: 40, height: 50), problems: [], remaining: 26)
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn), .picture(second)]) { _ in } atReceipt: {
            await MainActor.run { box.seen.append(box.model?.state ?? .offer) }
        }
        let model = await stage.model(service)
        box.model = model

        await model.seeItOnMe()
        await model.seeItOnMe()

        let disk = await service.keptAtReceipt
        #expect(disk.count == 2)
        #expect(disk[0].count == 1 && disk[0][0].suffix(drawn.image.count) == drawn.image)
        #expect(disk[1].count == 1 && disk[1][0].suffix(second.image.count) == second.image)
        #expect(box.seen == [.picture(drawn.image, remaining: 27), .picture(second.image, remaining: 26)])
    }

    /// The photo deleted while the receipt was sent: the picture of it comes off the screen.
    @Test func aPictureIsTakenOffTheScreenWhenThePhotoIsGoneAfterTheReceipt() async {
        let store = stage.store
        let service = stage.service([.picture(drawn)]) { _ in } atReceipt: { try? store.delete() }
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .offer)
        #expect(stage.keptFiles == 0)
    }

    /// A studio photo landed during the wait: the key is another, the outfit the same. The picture that was paid
    /// for is shown, not the button.
    @Test func aPictureForTheSameOutfitIsShownThoughAPiecesPictureChangedMeanwhile() async {
        var pictures = stage.pictures
        pictures["tee"] = TryOnFixtures.cutout(width: 230, height: 150)
        let changed = TryOnInputs(outfit: stage.outfit, pictures: pictures, kinds: ["tee": .studio])
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)]) { _ in await box.model?.show(changed) }
        let model = await stage.model(service)
        box.model = model

        await model.seeItOnMe()

        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    /// With the phone locked the photo's files can't be read. That isn't a photo taken back: nothing is thrown
    /// away, the proxy keeps its copy, and the same attempt is asked again.
    @Test func aPhotoThatCannotBeReadIsNotAChangedPhoto() async throws {
        let revision = stage.store.keptFolder.deletingLastPathComponent().appending(path: "person.revision")
        let readable = try FileManager.default.attributesOfItem(atPath: revision.path)[.posixPermissions]
        let service = stage.service([.picture(drawn)]) { asked in
            guard asked == 1 else { return }
            try? FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: revision.path)
        }
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .failed(.couldNotMake(.tryAgain)))
        #expect(await service.receipts.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: readable as Any], ofItemAtPath: revision.path)
        await model.seeItOnMe()
        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id == asked[1].id)
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    /// The proxy keeps its copy when the phone couldn't keep its own.
    @Test func aPictureThatCannotBeKeptIsShownAndNoReceiptIsSent() async throws {
        // A file where the folder of kept pictures goes: nothing can be written in it.
        try Data("in the way".utf8).write(to: stage.store.keptFolder)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .picture(drawn.image, remaining: 27))
        #expect(await service.receipts.isEmpty)
    }

    /// A photo deleted or replaced as the reply comes gets no picture of the old one written back, or shown.
    @Test func aPictureForAPhotoReplacedMeanwhileIsNeitherKeptNorShown() async {
        let store = stage.store
        let service = stage.service([.picture(drawn)]) { _ in
            _ = try? store.save(TryOnFixtures.cameraJPEG(width: 1200, height: 1600))
        }
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .failed(.couldNotMake(.tryAgain)))
        #expect(stage.keptFiles == 0)
        #expect(await service.receipts.count == 1, "the proxy is told to drop its copy")
    }

    /// The proxy shows a picture with a piece drawn wrong, with a note under it. A refusal that names a piece anyway
    /// (a proxy from before) says what any refusal says, and names nothing.
    @Test func aRefusalNamingAPieceSaysWhatAnyRefusalSays() async {
        let refused = TryOnError.rejected(
            findings: [TryOnFinding(problem: .pieceWrong, piece: 1)],
            counted: false,
            remaining: 28
        )
        let model = await stage.model(stage.service([.failure(refused)]))

        await model.seeItOnMe()

        #expect(model.failure?.message ==
            "Google's picture didn't come out right, so FitMe didn't show it. Try again. This one didn't count.")
    }

    // MARK: Asking again

    @Test func stillBeingMadeAsksAgainWithTheSameAttemptAndStopsAfterEight() async throws {
        let service = stage.service([.failure(.stillMaking)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 8)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(try Set(asked.map { try $0.body() }).count == 1)
        #expect(model.state == .failed(.couldNotMake(.tryAgain)))

        // The proxy may yet finish it: Try again asks for the same one, never a second picture.
        await model.seeItOnMe()
        #expect(await service.asked.count == 16)
        #expect(await Set(service.asked.map(\.id)).count == 1)
    }

    @Test func aPictureAfterStillBeingMadeIsShown() async {
        let service = stage.service([.failure(.stillMaking), .failure(.stillMaking), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .picture(drawn.image, remaining: 27))
        #expect(await service.asked.count == 3)
        #expect(await Set(service.asked.map(\.id)).count == 1)
    }

    /// After an end that doesn't say whether a picture was drawn, the same attempt is asked: a new one could count
    /// a second picture.
    @Test(arguments: [
        TryOnError.noConnection, .unreadable, .failed(status: 500, type: nil), .failed(status: 503, type: "other"),
    ])
    func tryAgainAfterAnUnclearEndAsksWithTheSameAttempt(error: TryOnError) async throws {
        let service = stage.service([.failure(error), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        #expect(model.failure?.actions == [.tryAgain])
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id == asked[1].id)
        #expect(try asked[0].body() == asked[1].body())
        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    /// The same when the button is tapped afresh for the same outfit, pictures and photo.
    @Test func seeItOnMeAfterAnUnclearEndStillAsksWithTheSameAttempt() async {
        let service = stage.service([.failure(.noConnection), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id == asked[1].id)
    }

    @Test(arguments: [
        TryOnError.rejected(remaining: 26), .unchecked(remaining: 26), .noPicture, .gone, .photoChanged,
    ])
    func tryAgainAfterAClearEndIsANewAttempt(error: TryOnError) async {
        let service = stage.service([.failure(error), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id != asked[1].id)
    }

    @Test func tryAgainOnAPictureIsANewAttempt() async {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id != asked[1].id)
        #expect(stage.keptFiles == 1, "the last picture of the outfit, in place of the one before")
    }

    /// Every unclear attempt is held, each for its own outfit: back on the first outfit, its attempt is asked, not
    /// a new one, and never for the outfit seen in between.
    @Test func anUnclearAttemptIsStillThereAfterAnotherOutfitWasTried() async throws {
        let swapped = Outfit(items: [
            TryOnModelFixture.item("shirt", .top), TryOnModelFixture.item("jeans", .bottom),
            TryOnModelFixture.item("boots", .shoes),
        ])
        // The shirt's picture is the tee's: the two outfits differ in nothing but which pieces they are, so what a
        // picture would be drawn from (the key) is the same for both.
        var pictures = stage.pictures
        pictures["shirt"] = pictures["tee"]
        let other = TryOnInputs(outfit: swapped, pictures: pictures)
        let service = stage.service([.failure(.noConnection), .failure(.noConnection), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.show(other)
        await model.seeItOnMe()
        await model.show(stage.inputs)
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 3)
        #expect(asked[1].id != asked[0].id, "the other outfit never gets the first one's attempt")
        #expect(asked[2].id == asked[0].id)
        #expect(try asked[2].body() == asked[0].body())
    }

    /// Leaving the app during the wait doesn't cut the request off: background time is held from the ask until the
    /// picture is kept and the proxy told.
    @Test func backgroundTimeIsHeldForTheWholeTryOn() async {
        let activity = stage.activity
        let held = TryOnModelBox()
        let service = stage.service([.picture(drawn)]) { _ in
            await MainActor.run { held.seen.append(activity.holding == 1 ? .waiting : .offer) }
        } atReceipt: {
            await MainActor.run { held.seen.append(activity.holding == 1 ? .waiting : .offer) }
        }
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(held.seen == [.waiting, .waiting], "held while asked and while the receipt went")
        #expect(activity.holding == 0)
        #expect(activity.ended.count == 1)
    }

    // MARK: The outfit changes meanwhile

    /// A swap while the picture is on its way: it's kept for the outfit it shows, and the screen shows the button
    /// for the outfit that's there now.
    @Test func aPictureForAnOutfitNoLongerShownIsKeptForItAndNotShown() async {
        let swapped = Outfit(items: [
            TryOnModelFixture.item("shirt", .top), TryOnModelFixture.item("jeans", .bottom),
            TryOnModelFixture.item("boots", .shoes),
        ])
        var pictures = stage.pictures
        pictures["shirt"] = pictures["tee"]
        let other = TryOnInputs(outfit: swapped, pictures: pictures)
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)]) { _ in await box.model?.show(other) }
        let model = await stage.model(service)
        box.model = model

        await model.seeItOnMe()

        #expect(model.state == .offer)
        #expect(stage.keptFiles == 1)
        await model.show(stage.inputs)
        #expect(model.state == .picture(drawn.image, remaining: nil), "back on the first outfit, its picture is there")
    }
}
