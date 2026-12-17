import Foundation
import Testing
@testable import FitMe

/// The picture a failed "Try again" keeps up, as the page shows it (`TryOnSection.shownPicture`): in the same frame,
/// with the failure's count and its line, and "Try again" only as the failure offers it.
@MainActor
struct TryOnFailedRetryScreenTests {
    private let drawn = TryOnModelFixture.drawn

    private var picture: TryOnModel.State {
        .picture(drawn.image, remaining: 27)
    }

    /// The picture as it was, in the same frame, with what's left of the month as the failure says it and its "Try
    /// again" only when the failure offers one.
    @Test func theSectionShowsTheKeptPictureWithTheFailure() {
        let refused = TryOnFailure(
            .rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: false, remaining: 27),
            now: .now,
            locale: Locale(identifier: "en_GB")
        )
        let kept = TryOnModel.State.picture(drawn.image, remaining: 27, note: "A note.")
        let shown = TryOnSection.shownPicture(.failed(refused), redrawing: nil, fallback: kept)

        #expect(shown == TryOnSection.ShownPicture(
            picture: drawn.image,
            remaining: 27,
            note: nil,
            isRedrawing: false,
            failure: refused
        ))
        #expect(shown?.canTryAgain == true)
        #expect(TryOnSection.shownPicture(.failed(refused), redrawing: nil, fallback: nil) == nil)
    }

    @Test func noConnectionShowsNoCount() {
        let failure = TryOnFailure(.noConnection, now: .now, locale: Locale(identifier: "en_GB"))
        let shown = TryOnSection.shownPicture(.failed(failure), redrawing: nil, fallback: picture)

        #expect(shown?.remaining == nil)
        #expect(shown?.canTryAgain == true)
    }

    /// The month used, however it was said: none left on the picture, the reset day in the line, and no "Try again".
    @Test(arguments: [
        TryOnError.monthUsed, .unchecked(remaining: 0),
        .rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: true, remaining: 0),
    ])
    func theMonthUsedShowsNoneLeftAndNoTryAgain(_ error: TryOnError) {
        let failure = TryOnFailure(error, now: .now, locale: Locale(identifier: "en_GB"))
        let shown = TryOnSection.shownPicture(.failed(failure), redrawing: nil, fallback: picture)

        #expect(shown?.remaining == 0)
        #expect(shown?.canTryAgain == false)
        #expect(shown?.failure == failure)
    }

    /// Someone else in the picture: the line keeps its way to Settings, and "Try again" is on the picture.
    @Test func aDifferentPersonKeepsTheWayToSettings() {
        let failure = TryOnFailure(
            .rejected(findings: [TryOnFinding(problem: .differentPerson)], counted: false, remaining: 27),
            now: .now,
            locale: Locale(identifier: "en_GB")
        )
        let shown = TryOnSection.shownPicture(.failed(failure), redrawing: nil, fallback: picture)

        #expect(shown?.canTryAgain == true)
        #expect(shown?.failure?.actions.contains(.openSettings) == true)
    }

    /// Dimmed under the wait, then back over the failure: the same picture, so the same size, and nothing above it
    /// moves. Only its dimming and what's under it change.
    @Test func thePictureKeepsItsFrame() throws {
        let failure = TryOnFailure.couldNotMake(.tryAgain)
        let redrawn = try #require(TryOnSection.shownPicture(.waiting, redrawing: picture))
        let kept = try #require(TryOnSection.shownPicture(.failed(failure), redrawing: nil, fallback: picture))

        #expect(kept.picture == redrawn.picture)
        #expect(redrawn.isRedrawing)
        #expect(!kept.isRedrawing)
        #expect(redrawn.failure == nil)
        #expect(kept.failure == failure)
    }

    // MARK: The line

    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func failure(_ error: TryOnError) -> TryOnFailure {
        TryOnFailure(error, now: now, locale: Locale(identifier: "en_GB"))
    }

    /// None left after this one: the line keeps the failure's own words and says when try-ons come back, as the month
    /// used does.
    @Test(arguments: [
        TryOnError.unchecked(remaining: 0),
        .rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: true, remaining: 0),
    ])
    func noneLeftSaysWhenTryOnsComeBack(_ error: TryOnError) {
        let failure = Self.failure(error)
        let month = Self.failure(.monthUsed)

        #expect(failure.line.hasPrefix(failure.message))
        #expect(failure.line.hasSuffix(month.message))
        #expect(month.line == month.message, "said once")
    }

    @Test func aDifferentPersonWithNoneLeftKeepsItsReasonAndSettings() {
        let failure = Self.failure(
            .rejected(findings: [TryOnFinding(problem: .differentPerson)], counted: true, remaining: 0)
        )

        #expect(failure.line.hasPrefix(failure.message))
        #expect(failure.line.contains("More on"))
        #expect(failure.actions == [.openSettings])
    }

    @Test(arguments: [
        TryOnError.noConnection, .unchecked(remaining: 3), .unchecked(remaining: nil),
        .rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: false, remaining: 27),
    ])
    func someLeftIsTheMessageAlone(_ error: TryOnError) {
        let failure = Self.failure(error)

        #expect(failure.line == failure.message)
    }
}
