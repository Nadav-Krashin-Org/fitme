import CoreGraphics
import Testing
@testable import FitMe

/// "See it on me" on the occasion tag's row in the outfit's page (Nadav picked it, option 2: "the button placement is
/// terrible" under the collage), never over the collage and with no row of its own.
@MainActor
struct OccasionTryOnRowTests {
    private typealias Row = OccasionTryOnLayout

    /// Each subview at the width it's offered: what it measures at its ideal size when that fits, else at the width
    /// given, taller by the lines it wraps to.
    private static func measure(_ ideal: [CGSize]) -> (Int, CGFloat) -> CGSize {
        { index, width in
            let size = ideal[index]
            guard size.width > width else { return size }
            let lines = (size.width / width).rounded(.up)
            return CGSize(width: width, height: size.height * lines)
        }
    }

    private func frames(_ ideal: [CGSize], width: CGFloat) -> [CGRect] {
        Row.frames(ideal: ideal, width: width, measure: Self.measure(ideal))
    }

    /// The tag on the left and the button on the right, on one row, each centered on it.
    @Test func theTagAndTheButtonShareARowWhenTheyFit() {
        let placed = frames([CGSize(width: 60, height: 22), CGSize(width: 130, height: 44)], width: 360)
        #expect(placed == [
            CGRect(x: 0, y: 11, width: 60, height: 22),
            CGRect(x: 230, y: 0, width: 130, height: 44),
        ])
        #expect(Row.size(of: placed, width: 360) == CGSize(width: 360, height: 44))
    }

    /// An outfit with no occasion: the button alone, on the right.
    @Test func withNoTagTheButtonIsOnTheRight() {
        let placed = frames([CGSize(width: 130, height: 44)], width: 360)
        #expect(placed == [CGRect(x: 230, y: 0, width: 130, height: 44)])
    }

    /// A large text size: they don't fit side by side, so the button goes under the tag, on the left, rather than
    /// either being cut short or over the other.
    @Test func whenTheyDontFitTheButtonGoesUnderTheTag() {
        let placed = frames([CGSize(width: 200, height: 40), CGSize(width: 200, height: 60)], width: 360)
        #expect(placed == [
            CGRect(x: 0, y: 0, width: 200, height: 40),
            CGRect(x: 0, y: 40 + Row.lineSpacing, width: 200, height: 60),
        ])
        #expect(Row.size(of: placed, width: 360) == CGSize(width: 360, height: 40 + Row.lineSpacing + 60))
    }

    /// The largest sizes: one wider than the page wraps to the page's width, taller, and nothing overlaps.
    @Test func oneWiderThanThePageWrapsToItsWidth() {
        let placed = frames([CGSize(width: 420, height: 50), CGSize(width: 500, height: 70)], width: 300)
        #expect(placed == [
            CGRect(x: 0, y: 0, width: 300, height: 100),
            CGRect(x: 0, y: 100 + Row.lineSpacing, width: 300, height: 140),
        ])
        #expect(!placed[0].intersects(placed[1]))
        #expect(placed.allSatisfy { $0.maxX <= 300 })
    }

    /// Just fits, with the gap between them: still one row.
    @Test func exactlyFittingStaysOnOneRow() {
        let placed = frames([CGSize(width: 100, height: 22), CGSize(width: 248, height: 44)], width: 100 + 12 + 248)
        #expect(placed.map(\.minY) == [11, 0])
        #expect(placed[1].minX - placed[0].maxX == Row.spacing)
    }

    /// The button shows on the tag's row only while there's a try-on to offer (`TryOnModel.offersButton`): not
    /// without try-on, nor while another screen's try-on of the outfit is on its way, nor once there's a wait.
    @Test func theRowShowsTheButtonOnlyWhileATryOnIsOffered() async throws {
        #expect(!OccasionTryOnRow.showsButton(nil))

        let stage = try TryOnModelFixture()
        let model = await stage.model(stage.service([.picture(TryOnModelFixture.drawn)]))
        #expect(OccasionTryOnRow.showsButton(model))

        #expect(stage.inFlight.reserve(stage.outfit.compositionID))
        #expect(!OccasionTryOnRow.showsButton(model))
        stage.inFlight.release(stage.outfit.compositionID)

        await model.seeItOnMe()
        #expect(model.state != .offer)
        #expect(!OccasionTryOnRow.showsButton(model))
    }
}
