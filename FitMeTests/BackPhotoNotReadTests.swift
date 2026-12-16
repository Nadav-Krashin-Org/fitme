import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// When a back photo isn't read, or its reading isn't what counts: the owner's word, a piece whose back outfits
/// don't see, a photo the phone won't send, and why Claude didn't answer.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct BackPhotoNotReadTests {
    typealias Fixture = BackPhotoReadingFixture
    private let fixture = Fixture()

    // MARK: The owner's word without a reading

    /// With nothing read there's no reading to go back to: the rows offer to read the photo, and the owner's word
    /// stays over the reading when it lands. Only then can he go back to it.
    @Test func thePhotosReadingIsOfferedOnlyOnceThereIsOne() async throws {
        let record = try fixture.piece(back: Fixture.old)
        let reader = fixture.reader()
        func rows() throws -> BackLookEdit {
            try #require(BackLookEdit(record: record, reader: reader))
        }
        #expect(try rows().offer == .read)

        try rows().set(BackLook(pattern: .solid, isStatement: false))

        #expect(try rows().isOwners)
        #expect(try rows().offer == .read, "nothing was read: no reading to use")

        try rows().read()
        await settled(reader.read(record))

        #expect(record.backReading == FakeBackTagger.first)
        #expect(try rows().look == BackLook(pattern: .solid, isStatement: false), "his word still counts")
        #expect(try rows().offer == .usePhotoReading)
    }

    // MARK: A piece whose back isn't counted

    /// Outfits never see a bag's back. Its photo is kept and shown; reading it would send a photo and use the
    /// allowance for nothing, and rows for it would promise what the engine doesn't do.
    @Test func anExtrasBackPhotoIsKeptAndNotRead() async throws {
        let record = try fixture.piece(back: nil)
        record.category = .bag
        let tagger = FakeBackTagger()
        let reader = fixture.reader(tagger)

        await settled(fixture.editor(reader).replace(on: record) { Fixture.new })

        #expect(record.backPhoto == Fixture.new)
        #expect(tagger.calls == 0)
        #expect(reader.read(record) == nil)
        #expect(BackLookEdit(record: record, reader: reader) == nil)
        #expect(reader.problem(for: record) == nil)
    }

    /// Read as a top, then filed as a bag: the look it has no longer counts.
    @Test func aLookReadBeforeThePieceBecameAnExtraDoesntCount() throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.first
        #expect(record.item.backLook == FakeBackTagger.first)

        record.category = .bag

        #expect(record.backLook == nil)
        #expect(record.item.backLook == nil)
    }

    // MARK: A reading that can't be stored

    @Test func aReadingThatCantBeStoredIsNotShown() async throws {
        let record = try fixture.piece(back: Fixture.old)
        record.backReading = FakeBackTagger.second
        let reader = fixture.reader(save: { _ in throw SaveFailed() })

        await settled(reader.read(record))

        #expect(record.backReading == FakeBackTagger.second, "what was stored before")
        #expect(reader.problem(for: record) != nil)
    }

    // MARK: A photo that may show more than the piece

    @Test(arguments: [BackPhotoRefusal.personOrSurface, .noCutout])
    func aPhotoThePhoneWontSendIsKeptWithTheReason(refusal: BackPhotoRefusal) async throws {
        let record = try fixture.piece(back: nil)
        let tagger = FakeBackTagger()
        var processor = fixture.processor()
        processor.backRefusal = refusal
        let reader = fixture.reader(tagger, processor: processor)

        await settled(fixture.editor(reader).replace(on: record) { Fixture.new })

        #expect(tagger.calls == 0)
        #expect(record.backPhoto == Fixture.new)
        #expect(record.backReading == nil)
        let expected = switch refusal {
        case .personOrSurface:
            "This photo shows a person or what the piece lies on, so it isn't sent. Use one of the piece alone, "
                + "laid flat or on a hanger, or set it yourself."
        case .noCutout:
            "FitMe couldn't pick the piece out of this photo. Try one on a plain background, or set it yourself."
        }
        #expect(reader.problem(for: record) == expected)
    }

    /// Claude's failures are worded as they are everywhere, with the store check's way out. One per kind the back's
    /// own wording once got wrong.
    @Test func whyClaudeDidntAnswerIsSaidAsEverywhere() {
        let errors: [any Error] = [
            ClaudeError.missingAPIKey, ClaudeError.unavailable, ClaudeError.refusal(category: nil),
            ClaudeError.consentNeeded,
            ClaudeError.api(status: 503, type: "ai_paused", message: nil),
            ClaudeError.api(status: 429, type: "daily_cap", message: nil),
            ClaudeError.api(status: 429, type: "allowance_exceeded", message: nil),
            ClaudeError.api(status: 401, type: "attestation_failed", message: nil),
            ClaudeError.api(status: 401, type: nil, message: nil),
            URLError(.timedOut), TaggingError.invalidTags,
        ]
        for error in errors {
            for access in [ClaudeAccessKind.proxy, .ownKey] {
                #expect(
                    BackPhotoReader.message(for: error, access: access)
                        == StoreCheckModel.message(for: error, access: access)
                )
            }
        }
        #expect(
            BackPhotoReader.message(for: ImagePipelineError.unreadableImage, access: .proxy)
                == "FitMe couldn't open this photo. Try another one, or set it yourself."
        )
    }
}
