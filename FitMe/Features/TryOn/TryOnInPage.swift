import SwiftUI

/// Look A, "the picture in the page": the try-on's picture across the page above the pieces, in no card, up to
/// about 70% of the screen tall, with what's left of the month as a badge on it. One of two looks being chosen
/// between (`TryOnStyle`).
struct TryOnInPage: View {
    let picture: Data
    let remaining: Int?
    /// The content's width and the height of the screen's scrolling area.
    let room: CGSize

    var body: some View {
        TryOnPictureView(
            picture: picture,
            room: CGSize(width: room.width, height: room.height * 0.7),
            badge: remaining.map(TryOnPictureView.left)
        )
    }
}
