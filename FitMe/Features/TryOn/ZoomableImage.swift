import SwiftUI
import UIKit

/// A picture that pinches from fitting the screen up to four times that, pans while zoomed, and toggles between fit
/// and close up on a double tap. SwiftUI's own gestures can't pan and zoom together the way Photos does, so it's a
/// scroll view.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let label: String

    func makeUIView(context _: Context) -> ZoomingView {
        ZoomingView(image: image, label: label)
    }

    func updateUIView(_: ZoomingView, context _: Context) {}

    /// The scroll view itself: the picture fitted and centered at 1x.
    final class ZoomingView: UIScrollView, UIScrollViewDelegate {
        static let mostZoom: CGFloat = 4
        /// Where a double tap zooms to from fit: close enough to see the cloth, not so close the outfit is lost.
        static let doubleTapZoom: CGFloat = 2.5

        private let imageView: UIImageView
        /// The size the picture was last fitted to: a new one (rotation, a sheet's first layout) fits it again.
        private var fittedTo = CGSize.zero

        init(image: UIImage, label: String) {
            imageView = UIImageView(image: image)
            super.init(frame: .zero)
            delegate = self
            minimumZoomScale = 1
            maximumZoomScale = Self.mostZoom
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            backgroundColor = .clear
            imageView.contentMode = .scaleAspectFit
            imageView.isAccessibilityElement = true
            imageView.accessibilityLabel = label
            imageView.accessibilityTraits = .image
            addSubview(imageView)
            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
            doubleTap.numberOfTapsRequired = 2
            addGestureRecognizer(doubleTap)
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            nil
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != fittedTo, let image = imageView.image {
                fittedTo = bounds.size
                zoomScale = minimumZoomScale
                let size = TryOnPictureView.fitted(image.size, in: bounds.size) ?? .zero
                imageView.frame = CGRect(origin: .zero, size: size)
                contentSize = size
            }
            center()
        }

        func viewForZooming(in _: UIScrollView) -> UIView? {
            imageView
        }

        func scrollViewDidZoom(_: UIScrollView) {
            center()
        }

        /// In the middle of the screen while the picture is smaller than it, and at the edges once it's larger.
        private func center() {
            imageView.center = CGPoint(
                x: max(contentSize.width, bounds.width) / 2,
                y: max(contentSize.height, bounds.height) / 2
            )
        }

        @objc private func toggleZoom(_ tap: UITapGestureRecognizer) {
            guard zoomScale == minimumZoomScale else {
                setZoomScale(minimumZoomScale, animated: true)
                return
            }
            // Around the point tapped, in the picture's own coordinates.
            let point = tap.location(in: imageView)
            let size = CGSize(width: bounds.width / Self.doubleTapZoom, height: bounds.height / Self.doubleTapZoom)
            zoom(
                to: CGRect(
                    x: point.x - size.width / 2,
                    y: point.y - size.height / 2,
                    width: size.width,
                    height: size.height
                ),
                animated: true
            )
        }
    }
}
