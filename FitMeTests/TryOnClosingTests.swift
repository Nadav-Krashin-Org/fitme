import Foundation
import Testing
@testable import FitMe

/// "See it on me" when the outfit screen closes: what's still finished, what's asked no more, and what the outfit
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
    /// closed wait never leaves the spinner up.
    @Test func oneTryOnAtATimeAndClosingClearsTheWait() async throws {
        let waiting = AsyncStream<Void>.makeStream()
        let service = stage.service([.failure(.stillMaking)])
        let model = await stage.model(service, pause: {
            waiting.continuation.yield()
            try await Task.sleep(for: .seconds(10))
        })

        let task = try #require(model.run { await $0.seeItOnMe() })
        #expect(model.run { await $0.seeItOnMe() } == nil, "refused at once, before the first has even started")
        var waits = waiting.stream.makeAsyncIterator()
        await waits.next()
        #expect(model.state == .waiting)
        model.close()
        #expect(model.state == .offer)
        await task.value

        #expect(await service.asked.count == 1)
        #expect(model.state == .offer)
    }

    @Test func closingTheScreenAsksNoMore() async throws {
        let waiting = AsyncStream<Void>.makeStream()
        let service = stage.service([.failure(.stillMaking)])
        let model = await stage.model(service, pause: {
            waiting.continuation.yield()
            // Until the try-on is called off. Ten seconds is a bound for a failing run, which then asks again and
            // fails the count below; a passing run never reaches it.
            try await Task.sleep(for: .seconds(10))
        })

        let task = try #require(model.run { await $0.seeItOnMe() })
        var waits = waiting.stream.makeAsyncIterator()
        await waits.next()
        model.close()
        await task.value

        #expect(await service.asked.count == 1)
        #expect(await service.receipts.isEmpty)
    }
}
