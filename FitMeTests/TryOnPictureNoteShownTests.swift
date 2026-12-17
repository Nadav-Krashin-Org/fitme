import Foundation
import Testing
@testable import FitMe

/// A picture with a piece drawn wrong carries its note wherever the picture goes: the reply, the outfit opened
/// again, a picture that couldn't be kept, and the picture another screen of the outfit kept.
@MainActor
struct TryOnPictureNoteShownTests {
    private let stage: TryOnModelFixture

    init() throws {
        stage = try TryOnModelFixture()
    }

    /// The first piece the request sends, drawn wrong.
    private var wrongFirst: TryOnPicture {
        TryOnPicture(
            image: TryOnModelFixture.drawn.image,
            problems: ["piece_wrong"],
            remaining: 27,
            findings: [TryOnFinding(problem: .pieceWrong, piece: 1)]
        )
    }

    private var first: String {
        stage.outfit.wearingOrder[0].name.lowercased()
    }

    private var note: String {
        "The \(first) didn't come out quite right. A studio photo of it can help."
    }

    @Test func thePictureIsShownWithItsNoteKeptAndTheProxyTold() async {
        let service = stage.service([.picture(wrongFirst)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .picture(wrongFirst.image, remaining: 27, note: note))
        #expect(await service.receipts.count == 1)
        // The picture and its findings, both on the phone before the proxy was told.
        #expect(await service.keptAtReceipt.first?.count == 2)
    }

    @Test func theOutfitOpenedAgainShowsTheNoteAgain() async {
        let first = await stage.model(stage.service([.picture(wrongFirst)]))
        await first.seeItOnMe()

        let reopened = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))

        #expect(reopened.state == .picture(wrongFirst.image, remaining: nil, note: note))
    }

    /// Names are the pieces' as shown now: the piece's picture since made its studio photo's no longer gets the
    /// advice to make one, only to try again.
    @Test func theNoteSaysWhatIsTrueOfThePiecesWhenShown() async throws {
        let model = await stage.model(stage.service([.picture(wrongFirst)]))
        await model.seeItOnMe()
        let id = try #require(stage.outfit.wearingOrder.first?.id)

        await model.show(TryOnInputs(outfit: stage.outfit, pictures: stage.pictures, kinds: [id: .studio]))

        #expect(model.state == .picture(
            wrongFirst.image,
            remaining: nil,
            note: "The \(first) didn't come out quite right. Trying again may draw it better."
        ))
    }

    @Test func aPictureThatCannotBeKeptIsShownWithItsNote() async throws {
        // A file where the folder of kept pictures goes: nothing can be written in it.
        try Data("in the way".utf8).write(to: stage.store.keptFolder)
        let service = stage.service([.picture(wrongFirst)])
        let model = await stage.model(service)

        await model.seeItOnMe()

        #expect(model.state == .picture(wrongFirst.image, remaining: 27, note: note))
        #expect(await service.receipts.isEmpty)
    }

    /// "Try again" brings a picture with nothing wrong: no note, now or when the outfit is opened again.
    @Test func aNewPictureWithNothingWrongHasNoNote() async {
        let service = stage.service([.picture(wrongFirst), .picture(TryOnModelFixture.drawn)])
        let model = await stage.model(service)

        await model.seeItOnMe()
        await model.seeItOnMe()

        #expect(model.state == .picture(TryOnModelFixture.drawn.image, remaining: 27))
        let reopened = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))
        #expect(reopened.state == .picture(TryOnModelFixture.drawn.image, remaining: nil))
    }

    /// The outfit opened again while the first screen's ask is out: it waits and sends nothing, then shows the
    /// picture the first kept, note and all. (Before, the second asked too and was answered "gone".)
    @Test func thePictureAnotherScreenKeptComesWithItsNote() async throws {
        let stage = stage
        let box = TryOnModelBox()
        let service = stage.service([.picture(wrongFirst)], beforeAnswer: { @MainActor _ in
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
        #expect(reopened.state == .picture(wrongFirst.image, remaining: nil, note: note))
    }

    /// The count and "Try again" on the picture behave as on any picture.
    @Test func aPictureWithANoteSendsAsAnyPicture() {
        let image = TryOnModelFixture.drawn.image
        #expect(TryOnSection.sends(.picture(image, remaining: 3, note: note)))
        #expect(!TryOnSection.sends(.picture(image, remaining: 0, note: note)))
        #expect(TryOnSection.note(for: .picture(image, remaining: 3, note: note), guessesShoes: true) == TryOnSection
            .feetNote)
    }
}
