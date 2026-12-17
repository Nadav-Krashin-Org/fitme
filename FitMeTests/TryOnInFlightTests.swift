import FitEngine
import Foundation
import os
import Testing
@testable import FitMe

/// One try-on per outfit in the whole app: while one is on its way, every other screen of the outfit shows the wait
/// and sends nothing, and the screen that owns it keeps what it got.
@MainActor
struct TryOnInFlightTests {
    private let stage: TryOnModelFixture
    private let drawn = TryOnModelFixture.drawn

    init() throws {
        stage = try TryOnModelFixture()
    }

    private var outfit: String {
        stage.outfit.compositionID
    }

    @Test func anOutfitIsReservedOnceUntilReleased() {
        let inFlight = TryOnInFlight()
        #expect(inFlight.reserve("a"))
        #expect(!inFlight.reserve("a"))
        #expect(inFlight.reserve("b"))
        #expect(inFlight.isReserved("a"))
        inFlight.release("a")
        #expect(!inFlight.isReserved("a"))
        #expect(inFlight.isReserved("b"))
        #expect(inFlight.reserve("a"))
    }

    /// Nadav: "When i press see it on me, and then exist the outfit and come back, it just looks normal like it
    /// wasnt pressed." Opened again while the first screen's ask is out: the wait, a tap that sends nothing, and the
    /// picture once the first lets go.
    @Test func theOutfitOpenedAgainWaitsForTheFirstScreensTryOn() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            guard let service = box.service else { return }
            box.model?.close()
            let reopened = await stage.model(service)
            box.seen.append(reopened.state)
            #expect(reopened.isOnItsWay(stage.inputs))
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
        #expect(box.seen == [.waiting, .waiting])
        #expect(box.seen.allSatisfy { !TryOnSection.showsButton(for: $0) }, "no button while it waits")
        #expect(await service.asked.count == 1)
        #expect(!reopened.isOnItsWay(stage.inputs))

        // What the screen does when the outfit is let go of (`TryOnHost`): read again, even for the same outfit.
        await reopened.show(stage.inputs)

        #expect(reopened.state == .picture(drawn.image, remaining: nil))
        #expect(await service.asked.count == 1)
    }

    /// Opened again during the pause between asks of a picture still being made: still the wait.
    @Test func theOutfitOpenedAgainBetweenAsksStillWaits() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service([.failure(.stillMaking), .picture(drawn)])
        box.service = service
        let model = await stage.model(service, pause: { @MainActor in
            guard let service = box.service else { return }
            box.model?.close()
            let reopened = await stage.model(service)
            await reopened.seeItOnMe()
            box.seen.append(reopened.state)
            box.reopened = reopened
        })
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        let reopened = try #require(box.reopened)
        await reopened.show(stage.inputs)

        #expect(box.seen == [.waiting])
        let asked = await service.asked
        #expect(asked.count == 2)
        #expect(Set(asked.map(\.id)).count == 1)
        #expect(reopened.state == .picture(drawn.image, remaining: nil))
    }

    /// The outfit open twice at once: the second screen's tap while the first's try-on is being prepared sends
    /// nothing, and that screen shows the wait.
    @Test func twoTapsOnTwoScreensSendOneRequest() async throws {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeSending: { @MainActor in
            await box.reopened?.seeItOnMe()
            if let second = box.reopened {
                box.seen.append(second.state)
            }
        })
        let first = await stage.model(service)
        let second = await stage.model(service)
        box.reopened = second
        #expect(second.state == .offer)

        let task = try #require(first.run { await $0.seeItOnMe() })
        await task.value

        #expect(await service.asked.count == 1)
        #expect(first.state == .picture(drawn.image, remaining: 27))
        #expect(!stage.inFlight.isReserved(outfit))
    }

    /// A screen already open on the outfit's picture turns to the wait when another screen's "Try again" takes the
    /// outfit (`TryOnHost` reads again as the reservation changes), and reads the same outfit again, not skipped as
    /// the same read, when it's let go of.
    @Test func aScreenAlreadyOpenTurnsToTheWaitAndReadsAgainAfter() async throws {
        let stage = stage
        await stage.model(stage.service([.picture(drawn)])).seeItOnMe()
        let box = TryOnModelBox()
        let again = TryOnPicture(image: TryOnFixtures.cameraJPEG(width: 31, height: 40), problems: [], remaining: 26)
        let service = stage.service([.picture(again)], beforeSending: { @MainActor in
            guard let second = box.reopened else { return }
            await second.show(stage.inputs)
            box.seen.append(second.state)
        })
        let first = await stage.model(service)
        let second = await stage.model(service)
        box.reopened = second
        #expect(second.state == .picture(drawn.image, remaining: nil))

        let task = try #require(first.run { await $0.seeItOnMe() })
        await task.value
        await second.show(stage.inputs)

        #expect(box.seen == [.waiting])
        #expect(first.state == .picture(again.image, remaining: 26))
        #expect(second.state == .picture(again.image, remaining: nil))
    }

    /// The screen that made the picture keeps it with its count when the outfit is let go of: reading again changes
    /// nothing on it.
    @Test func theOwningScreenKeepsItsFreshPicture() async {
        let model = await stage.model(stage.service([.picture(drawn)]))

        await model.seeItOnMe()
        #expect(!stage.inFlight.isReserved(outfit))
        await model.show(stage.inputs)

        #expect(model.state == .picture(drawn.image, remaining: 27))
    }

    /// The same for a live failure: its card stays, not the button a read would find.
    @Test func theOwningScreenKeepsItsFailureCard() async {
        let model = await stage.model(stage.service([.failure(.busyToday)]))

        await model.seeItOnMe()
        let card = model.state
        await model.show(stage.inputs)

        #expect(model.failure != nil)
        #expect(model.state == card)
    }

    /// Called off before anything was sent: the outfit is free again at once.
    @Test func calledOffBeforeSendingReleasesTheOutfit() async throws {
        let box = TryOnModelBox()
        let service = stage.service([.picture(drawn)], beforeSending: { @MainActor in box.model?.close() })
        let model = await stage.model(service)
        box.model = model

        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        #expect(await service.asked.isEmpty)
        #expect(!stage.inFlight.isReserved(outfit))
        let reopened = await stage.model(stage.service([.picture(drawn)]))
        #expect(reopened.state == .offer)
    }

    /// The screen's try-on of one outfit ends after it was swapped to another whose try-on (another screen's) is on
    /// its way: it shows the wait for that one, not the button or an old picture, and the picture once it ends.
    @Test func aSwapToAnOutfitOnItsWayEndsOnTheWait() async throws {
        let stage = stage
        let barefoot = TryOnInputs(
            outfit: Outfit(items: [TryOnModelFixture.item("tee", .top), TryOnModelFixture.item("jeans", .bottom)]),
            pictures: stage.pictures
        )
        let reachedB = AsyncStream<Void>.makeStream()
        let releasedB = AsyncStream<Void>.makeStream()
        let serviceB = stage.service([.picture(drawn)], beforeAnswer: { _ in
            reachedB.continuation.yield()
            for await _ in releasedB.stream {
                break
            }
        })
        let other = await stage.model(serviceB)
        await other.show(barefoot)
        let otherTask = try #require(other.run { await $0.seeItOnMe() })
        var reached = reachedB.stream.makeAsyncIterator()
        await reached.next()

        let box = TryOnModelBox()
        let serviceA = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            await box.model?.show(barefoot)
        })
        let model = await stage.model(serviceA)
        box.model = model
        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value

        #expect(model.state == .waiting)
        releasedB.continuation.finish()
        await otherTask.value
        await model.show(barefoot)
        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// As above, with a read of the outfit swapped to that started during this screen's try-on and comes back late:
    /// after the other try-on ended, but before the screen reads again for that. It's of the time before the other's
    /// picture, so it's discarded, and the read again shows the new picture.
    @Test func aReadFromBeforeTheWaitDoesNotHideTheNewPicture() async throws {
        let stage = stage
        let barefoot = TryOnInputs(
            outfit: Outfit(items: [TryOnModelFixture.item("tee", .top), TryOnModelFixture.item("jeans", .bottom)]),
            pictures: stage.pictures
        )
        let reachedB = AsyncStream<Void>.makeStream()
        let releasedB = AsyncStream<Void>.makeStream()
        let serviceB = stage.service([.picture(drawn)], beforeAnswer: { _ in
            reachedB.continuation.yield()
            for await _ in releasedB.stream {
                break
            }
        })
        let other = await stage.model(serviceB)
        await other.show(barefoot)
        let otherTask = try #require(other.run { await $0.seeItOnMe() })
        var reached = reachedB.stream.makeAsyncIterator()
        await reached.next()

        // The first read of the swapped-to outfit is made at once and held before it's handed back.
        let readHeld = AsyncStream<Void>.makeStream()
        let readLetGo = AsyncStream<Void>.makeStream()
        let readsOfB = OSAllocatedUnfairLock(initialState: 0)
        let keptRead: TryOnModel.KeptRead = { inputs, photo, last in
            let read = await TryOnKeptRead.onDisk(inputs, in: photo, since: last)
            guard inputs.outfit.compositionID == barefoot.outfit.compositionID,
                  readsOfB.withLock({ count in
                      count += 1
                      return count
                  }) == 1 else { return read }
            readHeld.continuation.yield()
            for await _ in readLetGo.stream {
                break
            }
            return read
        }
        let box = TryOnModelBox()
        let serviceA = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            guard let model = box.model else { return }
            box.reading = Task { await model.show(barefoot) }
            var held = readHeld.stream.makeAsyncIterator()
            await held.next()
        })
        let model = await stage.model(serviceA, keptRead: keptRead)
        box.model = model
        let task = try #require(model.run { await $0.seeItOnMe() })
        await task.value
        #expect(model.state == .waiting)

        releasedB.continuation.finish()
        await otherTask.value
        readLetGo.continuation.finish()
        await box.reading?.value
        // The screen reads again as the other try-on lets go of the outfit (`TryOnHost`).
        await model.show(barefoot)

        #expect(model.state == .picture(drawn.image, remaining: nil))
    }

    /// Swapped to an outfit another screen's try-on is drawing while this one's picture arrives: the picture isn't
    /// shown, and the wait stays while this one's receipt goes and after, not the other outfit's button.
    @Test func aSwapToAnOutfitOnItsWayKeepsTheWaitWhileTheReceiptGoes() async throws {
        let barefoot = TryOnInputs(
            outfit: Outfit(items: [TryOnModelFixture.item("tee", .top), TryOnModelFixture.item("jeans", .bottom)]),
            pictures: stage.pictures
        )
        #expect(stage.inFlight.reserve(barefoot.outfit.compositionID), "another screen's try-on of it")
        defer { stage.inFlight.release(barefoot.outfit.compositionID) }
        let box = TryOnModelBox()
        let reached = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let service = stage.service([.picture(drawn)], beforeAnswer: { @MainActor _ in
            await box.model?.show(barefoot)
        }, atReceipt: {
            reached.continuation.yield()
            for await _ in release.stream {
                break
            }
        })
        let model = await stage.model(service)
        box.model = model
        defer { release.continuation.finish() }

        let task = try #require(model.run { await $0.seeItOnMe() })
        var receipt = reached.stream.makeAsyncIterator()
        await receipt.next()

        #expect(model.state == .waiting)
        release.continuation.finish()
        await task.value
        #expect(model.state == .waiting)
        #expect(await service.receipts.count == 1)
    }

    /// A screen still showing the button when another screen's try-on takes the outfit (before it reads again):
    /// the capsule is already gone, though the state is still `.offer`.
    @Test func noButtonWhileTheOutfitIsReservedElsewhere() async {
        let model = await stage.model(stage.service([.picture(drawn)]))
        #expect(model.offersButton)

        #expect(stage.inFlight.reserve(outfit))

        #expect(model.state == .offer)
        #expect(!model.offersButton)
        stage.inFlight.release(outfit)
        #expect(model.offersButton)
    }

    /// A tap on an outfit reserved elsewhere never asks try-on's question: nothing could be sent anyway.
    @Test func aTapOnAReservedOutfitNeverAsksThePermission() async throws {
        let stage = try TryOnModelFixture(tryOn: .notAsked)
        let service = stage.service([.picture(drawn)])
        let model = await stage.model(service)
        #expect(stage.inFlight.reserve(stage.outfit.compositionID))

        await model.seeItOnMe()

        #expect(!model.isAskingPermission)
        #expect(await service.asked.isEmpty)
    }
}
