import SwiftUI

/// The try-on's picture in the page: across it under the collage, in no card, up to about 70% of the screen tall,
/// with what's left of the month and "Try again" on its corners.
struct TryOnInPage: View {
    let picture: Data
    let remaining: Int?
    /// The content's width and the height of the screen's scrolling area.
    let room: CGSize
    /// Under the wait of a "Try again" on it: the same picture at the same size, dimmed (`TryOnPictureView`).
    var isRedrawing = false
    /// Whether "Try again" is on it (`TryOnSection.ShownPicture.canTryAgain`).
    var canTryAgain: Bool?
    let tryAgain: () -> Void

    /// The picture's share of `room`: all its width, 70% of its height.
    private static func share(of room: CGSize) -> CGSize {
        CGSize(width: room.width, height: room.height * 0.7)
    }

    /// The size a picture of `picture`'s size is shown at in `room`, waiting under a redraw or not.
    static func size(of picture: CGSize, in room: CGSize) -> CGSize? {
        TryOnPictureView.fitted(picture, in: share(of: room))
    }

    var body: some View {
        TryOnPictureView(
            picture: picture,
            size: { Self.size(of: $0, in: room) },
            remaining: remaining,
            isRedrawing: isRedrawing,
            canTryAgain: canTryAgain,
            tryAgain: tryAgain
        )
    }
}
