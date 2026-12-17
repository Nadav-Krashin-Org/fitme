import SwiftUI

/// The try-on's picture in the page: across it under the collage, in no card, up to about 70% of the screen tall,
/// with what's left of the month and "Try again" on its corners.
struct TryOnInPage: View {
    let picture: Data
    let remaining: Int?
    /// The content's width and the height of the screen's scrolling area.
    let room: CGSize
    let tryAgain: () -> Void

    var body: some View {
        TryOnPictureView(
            picture: picture,
            room: CGSize(width: room.width, height: room.height * 0.7),
            remaining: remaining,
            tryAgain: tryAgain
        )
    }
}
