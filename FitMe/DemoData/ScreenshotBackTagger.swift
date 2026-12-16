#if STAGING
import FitEngine
import Foundation

/// A back photo's reading for screenshots and trying it in the Simulator, with no network: every back is a print
/// that draws the eye, so the rows on the item screen and its effect on outfits can be seen. The photo still goes
/// through the pipeline first, so one the piece can't be cut out of stays "not read yet", as in the app.
struct ScreenshotBackTagger: BackTagging {
    func readBack(jpeg _: Data, name _: String, category _: ItemCategory) async throws -> BackLook {
        BackLook(pattern: .graphic, isStatement: true)
    }
}
#endif
