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

    /// The first screen closes mid-wait; the second asks for the same attempt and is told it's still being made.
    /// The first then keeps the picture and tells the proxy, so another ask would be answered "gone": the second
    /// finds the picture on the phone instead.
    @Test func theSecondScreenEndsOnThePictureTheFirstKeptWhileItWaited() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let waiting = AsyncStream<Void>.makeStream()
        let receipted = AsyncStream<Void>.makeStream()
        let service = stage.service(
            [.picture(drawn), .failure(.stillMaking), .failure(.gone)],
            beforeAnswer: { @MainActor ask in
                guard ask == 1, let service = box.service else { return }
                box.model?.close()
                let reopened = await stage.model(service, pause: {
                    waiting.continuation.finish()
                    for await _ in receipted.stream {
                        break
                    }
                })
                box.reopened = reopened
                box.reading = Task { await reopened.seeItOnMe() }
                for await _ in waiting.stream {
                    break
                }
            },
            atReceipt: { receipted.continuation.finish() }
        )
        box.service = service
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        await box.reading?.value

        let asked = await service.asked
        #expect(asked.count == 2, "nothing is asked once the picture is on the phone")
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(await service.receipts.count == 1)
        #expect(box.reopened?.state == .picture(drawn.image, remaining: nil))
    }

    /// The same, with the second screen's ask in flight as the first tells the proxy: it's answered "gone", and the
    /// picture is on the phone.
    @Test func goneIsNotAFailureWhenThePictureIsOnThePhone() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let secondAsked = AsyncStream<Void>.makeStream()
        let receipted = AsyncStream<Void>.makeStream()
        let service = stage.service(
            [.picture(drawn), .failure(.gone)],
            beforeAnswer: { @MainActor ask in
                guard ask == 1, let service = box.service else {
                    secondAsked.continuation.finish()
                    for await _ in receipted.stream {
                        break
                    }
                    return
                }
                box.model?.close()
                let reopened = await stage.model(service)
                box.reopened = reopened
                box.reading = Task { await reopened.seeItOnMe() }
                for await _ in secondAsked.stream {
                    break
                }
            },
            atReceipt: { receipted.continuation.finish() }
        )
        box.service = service
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        await box.reading?.value

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(box.reopened?.state == .picture(drawn.image, remaining: nil))
    }

    /// With nothing on the phone, "gone" is what it was.
    @Test func goneWithNothingKeptSaysItCouldNotBeMade() async {
        let service = stage.service([.failure(.gone)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .failed(.couldNotMake(.tryAgain)))
    }

    /// The second screen opened before the first kept the picture, so it shows the button. Tapped after, it finds
    /// the picture on the phone and sends nothing: the attempt is no longer held, and a new one would be paid for.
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
        #expect(reopened.state == .offer)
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
        #expect(model.state == .failed(TryOnFailure(
            .rejected(remaining: 26),
            pieces: stage.pieceNames,
            now: .now,
            locale: .current
        )))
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
