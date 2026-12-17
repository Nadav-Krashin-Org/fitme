import Foundation
import os
import Testing
@testable import FitMe

/// "See it on me" when the outfit screen closes: what's called off, what goes on to its end, and what the outfit
/// shows when it's opened again.
@MainActor
struct TryOnClosingTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// The screen closed as the picture arrived: it was counted, so it's kept and the proxy told. Only the screen
    /// isn't touched.
    @Test func aPictureThatArrivesAfterTheScreenClosedIsStillKept() async throws {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)]) { _ in await box.model?.close() }
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        #expect(stage.keptFiles == 1)
        #expect(await service.receipts.count == 1)
        #expect(model.state == .offer, "a closed screen shows no spinner and no picture")
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// The held attempts are the app's, not the screen's: "No connection", the outfit closed and opened again, and
    /// the tap asks for the attempt that may already have been drawn and counted.
    @Test func anUnclearAttemptOutlivesTheScreen() async throws {
        let service = stage.service([.failure(.noConnection), .picture(drawn)])
        let first = await stage.model(service)
        await first.seeItOnMe()
        first.close()

        let reopened = await stage.model(service)
        await reopened.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(asked[0].id == asked[1].id)
        #expect(try asked[0].body() == asked[1].body())
        #expect(reopened.state == .picture(drawn.image, remaining: 27))
    }

    /// Closed while the request is still being signed, or waiting for the app to come back to the foreground:
    /// nothing has gone out, so nothing does.
    @Test func closedBeforeTheRequestGoesOutSendsNothing() async throws {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeSending: { @MainActor in box.model?.close() })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        #expect(await service.asked.isEmpty)
        #expect(stage.keptFiles == 0)
        #expect(model.state == .offer)
        #expect(!stage.inFlight.isReserved(stage.outfit.compositionID), "the outfit is free for another try-on")
    }

    /// Closed before the tap's work has even started: nothing is asked and no spinner is left.
    @Test func closedBeforeItStartsLeavesTheButton() async throws {
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)

        let task = try #require(model.run { await $0.seeItOnMe() })
        model.close()
        await task.value

        #expect(model.state == .offer)
        #expect(await service.asked.isEmpty)
    }

    /// A second tap while a try-on is on its way starts nothing, so closing always calls off the one there is; and a
    /// closed wait never leaves the spinner up, even while the try-on goes on.
    @Test func oneTryOnAtATimeAndClosingClearsTheWait() async throws {
        let waiting = AsyncStream<Void>.makeStream()
        let resumed = AsyncStream<Void>.makeStream()
        let service = stage.service([.failure(.stillMaking), .picture(drawn)])
        let model = await stage.model(service, pause: {
            waiting.continuation.yield()
            for await _ in resumed.stream {
                break
            }
        })

        let task = try #require(model.run { await $0.seeItOnMe() })
        #expect(model.run { await $0.seeItOnMe() } == nil, "refused at once, before the first has even started")
        var waits = waiting.stream.makeAsyncIterator()
        await waits.next()
        #expect(model.state == .waiting)
        model.close()
        #expect(model.state == .offer)
        resumed.continuation.finish()
        await task.value

        #expect(await service.asked.count == 2)
        #expect(model.state == .offer)
    }

    /// Closed between asks of a picture still being made: the ask has gone out and the proxy counts the attempt
    /// once, so the try-on goes on to its end. It asks the same attempt, keeps the picture and tells the proxy; only
    /// the closed screen is left as it was. (Before, closing asked no more, and reopening the outfit showed the
    /// button until the picture turned up.)
    @Test func aClosedScreensTryOnKeepsAskingTheSameAttemptToItsPicture() async throws {
        let waiting = AsyncStream<Void>.makeStream()
        let closed = AsyncStream<Void>.makeStream()
        let service = stage.service([.failure(.stillMaking), .failure(.stillMaking), .picture(drawn)])
        let model = await stage.model(service, pause: {
            waiting.continuation.yield()
            for await _ in closed.stream {
                break
            }
        })

        let task = try #require(model.run { await $0.seeItOnMe() })
        var waits = waiting.stream.makeAsyncIterator()
        await waits.next()
        model.close()
        closed.continuation.finish()
        await task.value

        let asked = await service.asked
        #expect(asked.count == 3)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(stage.keptFiles == 1)
        #expect(await service.receipts == [asked[0].id])
        #expect(model.state == .offer, "the closed screen isn't changed to the picture")
        #expect(!stage.inFlight.isReserved(stage.outfit.compositionID))
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// Still being made, then no connection: an unclear end. The outfit is free again, and the attempt is still
    /// held, so the next tap asks the same one.
    @Test func stillMakingThenNoConnectionLetsGoOfTheOutfitAndHoldsTheAttempt() async {
        let service = stage.service([.failure(.stillMaking), .failure(.noConnection), .picture(drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.failure?.title == "No connection")
        #expect(!stage.inFlight.isReserved(stage.outfit.compositionID))
        let reopened = await stage.model(service)
        #expect(reopened.state == .offer)
        await reopened.seeItOnMe()

        let asked = await service.asked
        #expect(asked.count == 3)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(reopened.state == .picture(drawn.image, remaining: 27))
    }

    /// Closed while the second ask is being signed or waits to be sent: the first has gone out, so the attempt is
    /// the proxy's to finish. The second ask still goes, and the picture is kept and confirmed.
    @Test func closedBeforeALaterAskGoesOutStillFetchesThePicture() async throws {
        let box = TryOnModelBox()
        let sends = OSAllocatedUnfairLock(initialState: 0)
        let service = stage.service([.failure(.stillMaking), .picture(drawn)], beforeSending: { @MainActor in
            if sends.withLock({ count in
                count += 1
                return count
            }) == 2 {
                box.model?.close()
            }
        })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(stage.keptFiles == 1)
        #expect(await service.receipts == [asked[0].id])
        #expect(model.state == .offer)
        #expect(!stage.inFlight.isReserved(stage.outfit.compositionID))
    }

    /// A read of the kept picture that comes back after the screen closed changes nothing on it.
    @Test func aReadThatEndsAfterTheScreenClosedIsDiscarded() async {
        let reached = AsyncStream<Void>.makeStream()
        let resumed = AsyncStream<Void>.makeStream()
        let reads = OSAllocatedUnfairLock(initialState: 0)
        let model = await stage.model(stage.service([.picture(drawn)]), keptRead: { inputs, photo, _ in
            if reads.withLock({ count in
                count += 1
                return count
            }) == 2 {
                reached.continuation.yield()
                for await _ in resumed.stream {
                    break
                }
            }
            // Read whatever was read before, so a picture kept since would show.
            return await TryOnKeptRead.onDisk(inputs, in: photo, since: nil)
        })
        #expect(model.state == .offer)
        await stage.model(stage.service([.picture(drawn)]), inFlight: TryOnInFlight()).seeItOnMe()
        #expect(stage.keptFiles == 1)

        let reading = Task { await model.show(stage.inputs) }
        var reads2 = reached.stream.makeAsyncIterator()
        await reads2.next()
        model.close()
        resumed.continuation.finish()
        await reading.value

        #expect(model.state == .offer)
    }
}
