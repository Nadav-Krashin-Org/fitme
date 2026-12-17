import Foundation
import Testing
@testable import FitMe

/// The line under a try-on's picture when the check found a piece drawn wrong or left out (Nadav, 2026-12-17: show
/// "what came out with a small note about what came out not the best").
struct TryOnPictureNoteTests {
    private let pieces = [
        TryOnPieceName(name: "White Tee", showsStudio: false),
        TryOnPieceName(name: "Band Hoodie", showsStudio: false),
        TryOnPieceName(name: "Black Jeans", showsStudio: true),
    ]

    private func note(_ findings: [TryOnFinding]) -> String? {
        TryOnPictureNote.text(findings, pieces: pieces)
    }

    private func wrong(_ piece: Int?) -> TryOnFinding {
        TryOnFinding(problem: .pieceWrong, piece: piece)
    }

    private func missing(_ piece: Int?) -> TryOnFinding {
        TryOnFinding(problem: .pieceMissing, piece: piece)
    }

    @Test func aPieceDrawnWrongIsNamedWithTheStudioPhotoAdvice() {
        #expect(note([wrong(2)]) == "The band hoodie didn't come out quite right. A studio photo of it can help.")
    }

    /// Its picture already is its studio photo: making one is no advice.
    @Test func aPieceDrawnWrongFromItsStudioPhotoIsNamedAlone() {
        #expect(note([wrong(3)]) == "The black jeans didn't come out quite right.")
    }

    /// Said as who left it out, so a plural name reads right too ("The black jeans is missing" didn't).
    @Test func aPieceLeftOutIsNamed() {
        #expect(note([missing(2)]) == "Google left out the band hoodie.")
        #expect(note([missing(3)]) == "Google left out the black jeans.")
    }

    @Test func severalPiecesDrawnWrongAreNamedTogetherInTheRequestsOrderWithTheAdviceOnce() {
        #expect(note([wrong(2), wrong(1)]) ==
            "The white tee and band hoodie didn't come out quite right. A studio photo of them can help.")
        #expect(note([wrong(3), wrong(1), wrong(2)]) == "The white tee, band hoodie and black jeans didn't come out " +
            "quite right. A studio photo of the white tee and band hoodie can help.")
    }

    @Test func severalPiecesLeftOutAreNamedTogether() {
        #expect(note([missing(1), missing(3)]) == "Google left out the white tee and black jeans.")
    }

    /// One of the pieces drawn wrong is shown by its studio photo already: the advice names the one it's for.
    @Test func theAdviceIsForThePiecesWithoutAStudioPhoto() {
        #expect(note([wrong(3), wrong(2)]) ==
            "The band hoodie and black jeans didn't come out quite right. A studio photo of the band hoodie can help.")
    }

    /// Two sentences at most: a piece left out takes the advice's place.
    @Test func aPieceDrawnWrongAndOneLeftOutAreTwoSentencesWithNoAdvice() {
        #expect(note([missing(1), wrong(2)]) ==
            "The band hoodie didn't come out quite right. Google left out the white tee.")
    }

    /// A piece left out isn't also said to have come out wrong, nor "part of the outfit" twice.
    @Test func whatWasLeftOutIsSaidOnce() {
        #expect(note([wrong(1), missing(1)]) == "Google left out the white tee.")
        #expect(note([wrong(1), wrong(2), missing(1)]) ==
            "The band hoodie didn't come out quite right. Google left out the white tee.")
        #expect(note([wrong(nil), missing(nil)]) == "Google left out part of the outfit.")
        #expect(note([wrong(nil), wrong(2), missing(nil)]) ==
            "The band hoodie didn't come out quite right. Google left out part of the outfit.")
    }

    /// No piece named, or a number the request's pieces don't have: the outfit is said, never a wrong name.
    @Test(arguments: [nil, 0, -1, 4, Int.min, Int.max] as [Int?])
    func aFindingWithNoPieceItCanNameSpeaksOfTheOutfit(piece: Int?) {
        #expect(note([wrong(piece)]) == "Part of the outfit didn't come out quite right.")
        #expect(note([missing(piece)]) == "Google left out part of the outfit.")
    }

    /// A piece it can name says more than "part of the outfit", and the same piece found twice is said once.
    @Test func aNamedPieceIsSaidOnceAndInPlaceOfThePartOfTheOutfit() {
        #expect(note([wrong(nil), wrong(2), wrong(2), wrong(7)]) ==
            "The band hoodie didn't come out quite right. A studio photo of it can help.")
    }

    @Test func nothingAboutAPieceHasNoNote() {
        #expect(note([]) == nil)
        #expect(note([TryOnFinding(problem: .differentPerson), TryOnFinding(problem: .notATryOn)]) == nil)
    }

    @Test(arguments: [
        [
            TryOnFinding(problem: .pieceWrong, piece: 1),
            TryOnFinding(problem: .pieceWrong, piece: 2),
            TryOnFinding(problem: .pieceMissing, piece: 3)
        ],
        [TryOnFinding(problem: .pieceWrong), TryOnFinding(problem: .pieceMissing)],
        [TryOnFinding(problem: .pieceWrong, piece: 1), TryOnFinding(problem: .pieceMissing, piece: 1)],
        [
            TryOnFinding(problem: .pieceWrong, piece: 2),
            TryOnFinding(problem: .pieceWrong, piece: 3),
            TryOnFinding(problem: .pieceMissing, piece: 1),
            TryOnFinding(problem: .pieceMissing)
        ],
    ])
    func everyNoteIsAtMostTwoSentences(findings: [TryOnFinding]) throws {
        let text = try #require(note(findings))

        #expect((1 ... 2).contains(text.split(separator: ". ").count), "\(text)")
        #expect(text.hasSuffix("."))
    }
}
