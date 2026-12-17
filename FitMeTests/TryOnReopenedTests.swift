import Foundation
import Testing
@testable import FitMe

/// An outfit closed with its try-on on the way and opened again: two screens, one attempt, one photo folder. The
/// picture is paid for once, and the second screen never says it failed when the first one kept it.
@MainActor
struct TryOnReopenedTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// The first screen closes mid-wait, between asks of a picture still being made; the outfit opened again shows
    /// the wait and its tap sends nothing. The first goes on asking the same attempt, keeps the picture and tells the
    /// proxy; when it lets go of the outfit, the second reads again and shows that picture. (Before, the second
    /// showed the button and asked the same attempt itself.)
    @Test func theSecondScreenWaitsForTheFirstAndEndsOnItsPicture() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service(
            [.failure(.stillMaking), .picture(drawn)],
            beforeAnswer: { @MainActor ask in
                guard ask == 1, let service = box.service else { return }
                box.model?.close()
                let reopened = await stage.model(service)
                box.seen.append(reopened.state)
                await reopened.seeItOnMe()
                box.reopened = reopened
            }
        )
        box.service = service
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        let reopened = try #require(box.reopened)
        #expect(box.seen == [.waiting])
        #expect(reopened.state == .waiting)
        // What the screen does when the outfit is let go of (`TryOnHost`).
        await reopened.show(stage.inputs)

        let asked = await service.asked
        #expect(asked.count == 2, "the second screen's tap sent nothing")
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(await service.receipts.count == 1)
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// The same, with the picture on its way as the outfit is opened again: the wait, nothing sent, then the
    /// picture.
    @Test func theSecondScreenWaitsWhileTheFirstsAskIsOut() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            guard let service = box.service else { return }
            box.model?.close()
            let reopened = await stage.model(service)
            await reopened.seeItOnMe()
            box.seen.append(reopened.state)
            box.reopened = reopened
        })
        box.service = service
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        let reopened = try #require(box.reopened)
        await reopened.show(stage.inputs)

        #expect(box.seen == [.waiting])
        #expect(await service.asked.count == 1)
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// With nothing on the phone, "gone" is what it was.
    @Test func goneWithNothingKeptSaysItCouldNotBeMade() async {
        let service = stage.service([.failure(.gone)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .failed(.couldNotMake(.tryAgain)))
    }

    /// The second screen opened before the first kept the picture, so it shows the wait. Tapped once the first has
    /// let go and before it has read again, it finds the picture on the phone and sends nothing: the attempt is no
    /// longer held, and a new one would be paid for.
    @Test func aTapAfterTheFirstScreenKeptThePictureSendsNothing() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            guard let service = box.service else { return }
            box.model?.close()
            box.reopened = await stage.model(service)
        })
        box.service = service
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        let reopened = try #require(box.reopened)
        #expect(reopened.state == .waiting)
        await reopened.seeItOnMe()

        #expect(await service.asked.count == 1)
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// The picture this screen already shows is no reason to send nothing: Try again on it, and again after a plain
    /// no, each ask for a new picture.
    @Test func tryAgainStillAsksWhenTheKeptPictureIsTheOneAlreadySeen() async {
        let service = stage.service([.picture(drawn), .failure(.rejected(remaining: 26)), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.seeItOnMe()
        #expect(model.state == .failed(TryOnFailure(.rejected(remaining: 26), now: .now, locale: .current)))
        await model.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 3)
        #expect(Set(asked.map(\.id)).count == 3)
    }

    /// A picture that couldn't be written to the phone is still the proxy's to give: its attempt stays held, so the
    /// outfit opened again asks for that one, not for a new picture.
    @Test func aPictureThatCouldNotBeKeptIsAskedForAgainWithTheSameAttempt() async throws {
        // A file where the folder of kept pictures goes: nothing can be written in it.
        try Data("in the way".utf8).write(to: stage.store.keptFolder)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        await model.seeItOnMe()
        model.close()

        let reopened = await stage.model(service)
        await reopened.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(await service.receipts.isEmpty)
    }
}
