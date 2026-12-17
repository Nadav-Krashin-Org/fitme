import Foundation
import Testing
@testable import FitMe

/// What the screen says when a try-on gives no picture.
struct TryOnFailureTests {
    private let pieces = [
        TryOnPieceName(name: "White Tee", showsStudio: false),
        TryOnPieceName(name: "Band Hoodie", showsStudio: false),
        TryOnPieceName(name: "Black Jeans", showsStudio: true),
    ]

    private func says(_ error: TryOnError) -> TryOnFailure {
        TryOnFailure(
            error,
            pieces: pieces,
            now: Date(timeIntervalSince1970: 1_797_500_000),
            locale: Locale(identifier: "en_GB")
        )
    }

    private func refused(_ findings: [TryOnFinding], counted: Bool? = nil) -> TryOnFailure {
        says(.rejected(findings: findings, counted: counted, remaining: 12))
    }

    // MARK: A picture the check refused

    @Test func aPieceDrawnWrongIsNamed() {
        let failure = refused([TryOnFinding(problem: .pieceWrong, piece: 2)])

        #expect(failure.title == "Not shown")
        #expect(failure.message == "Google drew the band hoodie wrong, so FitMe didn't show it. " +
            "Prints and logos are the hardest to draw. Try again, or make a studio photo of it first.")
        #expect(failure.actions == [.tryAgain])
        #expect(failure.remaining == 12)
    }

    /// The piece's picture is already its studio photo: making one is no advice.
    @Test func aPieceDrawnWrongFromItsStudioPhotoIsNotSentToMakeOne() {
        let failure = refused([TryOnFinding(problem: .pieceWrong, piece: 3)])

        #expect(failure.message == "Google drew the black jeans wrong, so FitMe didn't show it. " +
            "Prints and logos are the hardest to draw. Try again.")
    }

    @Test func aPieceLeftOutIsNamed() {
        let failure = refused([TryOnFinding(problem: .pieceMissing, piece: 1)])

        #expect(failure.message == "Google left out the white tee, so FitMe didn't show it. Try again.")
        #expect(failure.actions == [.tryAgain])
    }

    /// The photo is added and changed in one place, Settings: the card sends there, and doesn't open the photo
    /// screen itself.
    @Test func someoneElseInThePictureSendsToSettingsForThePhoto() {
        let failure = refused([TryOnFinding(problem: .differentPerson)])

        #expect(failure.message == "The picture didn't look like you, so FitMe didn't show it. A photo facing " +
            "the camera in good light helps: you can change yours in Settings, under AI and privacy.")
        #expect(failure.actions == [.tryAgain, .openSettings])
    }

    @Test func withoutAPhotoTheCardSendsToSettings() {
        let failure = TryOnFailure.notStarted(TryOnFailure.NoPhotoOfUser())

        #expect(failure.title == "No photo of you yet")
        #expect(failure.message == "Add one in Settings, under AI and privacy.")
        #expect(failure.actions == [.openSettings])
    }

    @Test func aPictureThatIsNotATryOnSaysSo() {
        let failure = refused([TryOnFinding(problem: .notATryOn)])

        #expect(failure.message == "Google didn't draw you this time. Try again.")
        #expect(failure.actions == [.tryAgain])
    }

    /// No finding (a proxy from before them), a piece problem that names no piece, or a piece the request didn't
    /// have: nothing is named.
    @Test(arguments: [
        [TryOnFinding](),
        [TryOnFinding(problem: .pieceWrong)],
        [TryOnFinding(problem: .pieceMissing, piece: 4)],
        [TryOnFinding(problem: .pieceWrong, piece: 0)],
        [TryOnFinding(problem: .pieceWrong, piece: -1)],
        // A number no request has, and that can't even have one taken from it.
        [TryOnFinding(problem: .pieceMissing, piece: .min)],
        [TryOnFinding(problem: .pieceWrong, piece: .max)],
    ])
    func withNothingToNameItSaysThePictureDidNotComeOutRight(findings: [TryOnFinding]) {
        let failure = refused(findings)

        #expect(failure.title == "Not shown")
        #expect(failure.message == "Google's picture didn't come out right, so FitMe didn't show it. Try again.")
        #expect(failure.actions == [.tryAgain])
    }

    /// One reason is said. Someone else in the picture before a piece: a better photo is what helps then. A piece
    /// that can be named before one that can't.
    @Test func oneReasonIsSaidTheOneThatHelpsMost() {
        let both = refused([TryOnFinding(problem: .pieceWrong, piece: 1), TryOnFinding(problem: .differentPerson)])
        #expect(both.message.hasPrefix("The picture didn't look like you"))

        let pieces = refused([
            TryOnFinding(problem: .pieceMissing, piece: 1),
            TryOnFinding(problem: .pieceWrong),
            TryOnFinding(problem: .pieceWrong, piece: 2),
            TryOnFinding(problem: .pieceWrong, piece: 3),
        ])
        #expect(pieces.message.hasPrefix("Google drew the band hoodie wrong"))
    }

    @Test func aRefusalThatWasGivenBackSaysItDidNotCount() {
        let finding = [TryOnFinding(problem: .pieceMissing, piece: 1)]

        #expect(refused(finding, counted: false).message ==
            "Google left out the white tee, so FitMe didn't show it. Try again. This one didn't count.")
        #expect(refused([], counted: false).message ==
            "Google's picture didn't come out right, so FitMe didn't show it. Try again. This one didn't count.")
        // Counted, or a proxy that doesn't say: nothing is claimed.
        #expect(!refused(finding, counted: true).message.contains("count"))
        #expect(!refused(finding, counted: nil).message.contains("count"))
    }

    // MARK: What the proxy's refusal says

    @Test func aRefusalsBodySaysWhyAndWhetherItCounted() {
        let refusal = TryOnRefusal(body: Data(#"""
        {"type":"error","error":{"type":"tryon_rejected","message":"x"},
         "findings":[{"problem":"not_a_try_on"},{"problem":"a_problem_from_the_future","piece":1},
                     {"problem":"piece_missing","piece":3}],
         "counted":true}
        """#.utf8))

        // A problem this app doesn't know is left out; the rest are still said.
        #expect(refusal.findings == [
            TryOnFinding(problem: .notATryOn), TryOnFinding(problem: .pieceMissing, piece: 3),
        ])
        #expect(refusal.counted == true)
    }

    /// One finding that can't be read doesn't take the others, or the count, with it.
    @Test(arguments: [
        #"{"problem":5}"#, #"{"piece":2}"#, #""piece_wrong""#, #"{"problem":"piece_wrong","piece":"two"}"#,
        #"{"problem":"piece_wrong","piece":1.5}"#, #"{"problem":"piece_wrong","piece":1e40}"#, "null",
    ])
    func aFindingThatCannotBeReadIsLeftOutAlone(finding: String) {
        let body = #"{"findings":[{"problem":"piece_missing","piece":1},\#(finding),"# +
            #"{"problem":"different_person"}],"counted":false}"#

        let refusal = TryOnRefusal(body: Data(body.utf8))

        #expect(refusal.findings == [
            TryOnFinding(problem: .pieceMissing, piece: 1), TryOnFinding(problem: .differentPerson),
        ])
        #expect(refusal.counted == false)
    }

    /// Findings that aren't a list at all: the count is still read.
    @Test func findingsThatAreNotAListLeaveTheCount() {
        let refusal = TryOnRefusal(body: Data(#"{"findings":"none","counted":false}"#.utf8))

        #expect(refusal == TryOnRefusal(findings: [], counted: false))
    }

    /// A proxy from before the findings, or a body that isn't a refusal's: nothing is claimed.
    @Test(arguments: [
        #"{"type":"error","error":{"type":"tryon_rejected","message":"x"}}"#, "<html>", "",
        #"{"findings":"none","counted":"no"}"#, "[]",
    ])
    func aRefusalThatSaysNothingMoreHasNoReasonAndNoCount(body: String) {
        #expect(TryOnRefusal(body: Data(body.utf8)) == TryOnRefusal(findings: [], counted: nil))
    }

    // MARK: Every other reason

    @Test func eachFailureHasATitleItsWordsAndWhatCanBeDone() {
        for error in [TryOnError.unchecked(remaining: 3), .noPicture, .gone, .photoChanged, .unreadable] {
            #expect(says(error).title == "No picture")
            #expect(says(error).message == "Couldn't make it this time.")
            #expect(says(error).actions == [.tryAgain])
        }
        #expect(says(.unchecked(remaining: 3)).remaining == 3)
        #expect(says(.failed(status: 502, type: nil)).actions == [.tryAgain])
        // The request itself was refused (too large, say): it would be again.
        #expect(says(.failed(status: 413, type: "request_too_large")).actions == [])
        #expect(says(.failed(status: 413, type: nil)).message == "Couldn't make it this time.")
        #expect(says(.busyToday) == TryOnFailure(
            symbol: "hourglass",
            title: "Busy today",
            message: "Try-on is busy today. Try again tomorrow.",
            actions: []
        ))
        #expect(says(.noConnection).title == "No connection")
        #expect(says(.noConnection).actions == [.tryAgain])
        #expect(says(.paused).message == "FitMe's AI is paused for now. Try again later.")
        #expect(says(.paused).actions == [])
        #expect(says(.unavailable).message == "Try-on isn't available right now.")
        #expect(says(.unavailable).actions == [])
        #expect(says(.consentNeeded).actions == [.openSettings])
    }

    /// What each failure offers, exactly: trying again, going to Settings, both or nothing. The photo screen is
    /// reached from Settings alone, so no failure opens it.
    @Test func eachFailureOffersExactlyWhatHelps() {
        typealias Action = TryOnFailure.Action
        let offered: [(TryOnError, [Action])] = [
            (.rejected(remaining: nil), [.tryAgain]),
            (.rejected(findings: [TryOnFinding(problem: .differentPerson)], remaining: 3), [.tryAgain, .openSettings]),
            (.unchecked(remaining: nil), [.tryAgain]),
            (.noPicture, [.tryAgain]), (.gone, [.tryAgain]), (.photoChanged, [.tryAgain]),
            (.unreadable, [.tryAgain]), (.photoLocked, [.tryAgain]), (.stillMaking, [.tryAgain]),
            (.failed(status: 500, type: nil), [.tryAgain]), (.failed(status: 413, type: nil), []),
            (.monthUsed, []), (.busyToday, []), (.noConnection, [.tryAgain]), (.paused, []),
            (.consentNeeded, [.openSettings]), (.unavailable, []),
        ]
        for (error, actions) in offered {
            #expect(says(error).actions == actions, "\(error)")
        }
        #expect(TryOnFailure.notStarted(TryOnFailure.NoPhotoOfUser()).actions == [.openSettings])
        #expect(TryOnFailure.notStarted(TryOnFailure.UnusablePiece(name: "Tee")).actions == [])
        #expect(TryOnFailure.notStarted(CancellationError()).actions == [])
    }

    /// With none of the month's try-ons left, trying again could only end in "This month's try-ons are used": it
    /// isn't offered, as it isn't on a picture. Settings still is, where it was.
    @Test func withNoneLeftThisMonthTryingAgainIsNotOffered() {
        let counted = says(.rejected(
            findings: [TryOnFinding(problem: .pieceMissing, piece: 1)],
            counted: true,
            remaining: 0
        ))
        #expect(counted.actions == [])
        #expect(!counted.canTryAgain)
        #expect(counted.remaining == 0)

        let someoneElse = says(.rejected(
            findings: [TryOnFinding(problem: .differentPerson)],
            counted: true,
            remaining: 0
        ))
        #expect(someoneElse.actions == [.openSettings])

        #expect(says(.unchecked(remaining: 0)).actions == [])
        // One left, or a count the answer didn't give: still offered.
        #expect(says(.unchecked(remaining: 1)).actions == [.tryAgain])
        #expect(says(.unchecked(remaining: nil)).actions == [.tryAgain])
    }

    /// With none left there's no Try again button, so no refusal tells the user to try again (Nadav, 2026-12-17:
    /// "Fix the 'Try again.' text when none are left"). With some left, it still does.
    @Test func withNoneLeftNoRefusalSaysToTryAgain() {
        let findings: [[TryOnFinding]] = [
            [TryOnFinding(problem: .notATryOn)],
            [TryOnFinding(problem: .pieceWrong, piece: 2)],
            [TryOnFinding(problem: .pieceWrong, piece: 3)],
            [TryOnFinding(problem: .pieceMissing, piece: 1)],
            [],
        ]
        for finding in findings {
            let noneLeft = says(.rejected(findings: finding, counted: true, remaining: 0)).message
            #expect(!noneLeft.localizedCaseInsensitiveContains("try again"), "\(noneLeft)")
            #expect(noneLeft.hasSuffix("."), "\(noneLeft)")
            let someLeft = says(.rejected(findings: finding, counted: true, remaining: 3)).message
            #expect(someLeft.contains("Try again"), "\(someLeft)")
        }
        // The studio-photo advice stays, for another time.
        let wrong = says(.rejected(
            findings: [TryOnFinding(problem: .pieceWrong, piece: 2)],
            counted: true,
            remaining: 0
        ))
        #expect(wrong.message == "Google drew the band hoodie wrong, so FitMe didn't show it. " +
            "Prints and logos are the hardest to draw. A studio photo of it can help next time.")
    }

    /// Every failure fills the card: a symbol, a title and an explanation.
    @Test func everyFailureFillsTheCard() {
        let errors: [TryOnError] = [
            .rejected(remaining: nil), .unchecked(remaining: nil), .noPicture, .gone, .photoChanged, .unreadable,
            .photoLocked, .stillMaking, .failed(status: 500, type: nil), .monthUsed, .busyToday, .noConnection,
            .paused, .consentNeeded, .unavailable,
        ]
        let notStarted = [
            TryOnFailure.notStarted(TryOnFailure.NoPhotoOfUser()),
            .notStarted(TryOnFailure.UnusablePiece(name: "Tee")),
            .notStarted(CancellationError()),
        ]
        for failure in errors.map(says) + notStarted {
            #expect(!failure.symbol.isEmpty)
            #expect(!failure.title.isEmpty)
            #expect(!failure.message.isEmpty)
            #expect(failure.title != failure.message)
        }
    }

    /// The proxy's month is UTC's: on New Year's Eve in the evening, west of Greenwich, it's still "1 January".
    @Test(arguments: [
        ("2026-12-17T10:00:00Z", "1 January"), ("2026-12-31T23:30:00Z", "1 January"),
        ("2027-01-01T00:30:00Z", "1 February"), ("2026-06-30T12:00:00Z", "1 July"),
    ])
    func theMonthsTryOnsComeBackOnTheFirstOfTheNext(now: String, day: String) throws {
        let date = try Date(now, strategy: .iso8601)

        let failure = TryOnFailure(.monthUsed, now: date, locale: Locale(identifier: "en_GB"))

        #expect(failure.title == "This month's try-ons are used")
        #expect(failure.message == "You've used this month's 30 try-ons. More on \(day).")
        #expect(failure.actions == [])
    }
}
