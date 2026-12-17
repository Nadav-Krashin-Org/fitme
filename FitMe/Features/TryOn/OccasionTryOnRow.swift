import FitEngine
import SwiftUI

/// The occasion's tag in the outfit's page, with "See it on me" on its row while there's a try-on to offer (Nadav,
/// of the button under the collage: "First of all the button placement is terrible"; he picked this one of three):
/// no row of its own, never over the collage. The tag on the left, the button on the right; under the tag when the
/// two don't fit side by side (`OccasionTryOnLayout`). VoiceOver reads the tag, then the button.
struct OccasionTryOnRow: View {
    let occasion: Occasion?
    /// Missing where try-on doesn't show, or this build can't draw one.
    let tryOn: TryOnModel?

    /// Whether the button is on the row: while the outfit's first try-on is offered (`TryOnModel.offersButton`).
    /// Once there's a wait, a picture or a failure, they are under the collage, with "Try again" beside them.
    static func showsButton(_ tryOn: TryOnModel?) -> Bool {
        tryOn?.offersButton ?? false
    }

    var body: some View {
        if let tryOn, Self.showsButton(tryOn) {
            OccasionTryOnLayout {
                if let occasion {
                    Badge(text: occasion.title, tint: Theme.tint(for: occasion))
                }
                SeeItOnMeButton(model: tryOn)
            }
        } else if let occasion {
            Badge(text: occasion.title, tint: Theme.tint(for: occasion))
        }
    }
}

/// The tag and the button on one row, the tag on the left and the button on the right, each centered on it. When
/// they don't fit side by side (a large text size, a long occasion), the button goes under the tag, on the left, and
/// each is offered the page's width, wrapping to more lines rather than cut short or laid over the other. With no
/// tag, the button alone on the right.
struct OccasionTryOnLayout: Layout {
    /// Between the tag and the button, side by side.
    static let spacing: CGFloat = 12
    /// Between the tag and the button under it.
    static let lineSpacing: CGFloat = 8

    /// Where each goes in `width`, from its size when nothing limits it (`ideal`) and its size at a width
    /// (`measure`, for one too wide for the page).
    static func frames(ideal: [CGSize], width: CGFloat, measure: (Int, CGFloat) -> CGSize) -> [CGRect] {
        guard let last = ideal.indices.last else { return [] }
        let together = ideal.map(\.width).reduce(0, +) + spacing * CGFloat(ideal.count - 1)
        if together <= width {
            let height = ideal.map(\.height).max() ?? 0
            var x: CGFloat = 0
            return ideal.indices.map { index in
                let size = ideal[index]
                let left = index == last ? width - size.width : x
                x += size.width + spacing
                return CGRect(origin: CGPoint(x: left, y: (height - size.height) / 2), size: size)
            }
        }
        var y: CGFloat = 0
        return ideal.indices.map { index in
            let size = ideal[index].width <= width ? ideal[index] : measure(index, width)
            let frame = CGRect(x: 0, y: y, width: min(size.width, width), height: size.height)
            y = frame.maxY + lineSpacing
            return frame
        }
    }

    /// The row's size: the width it's given, as tall as what's in it.
    static func size(of frames: [CGRect], width: CGFloat) -> CGSize {
        CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = Self.width(proposal, subviews)
        return Self.size(of: Self.frames(for: subviews, width: width), width: width)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        for (subview, frame) in zip(subviews, Self.frames(for: subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private static func frames(for subviews: Subviews, width: CGFloat) -> [CGRect] {
        frames(ideal: subviews.map { $0.sizeThatFits(.unspecified) }, width: width) { index, width in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
    }

    /// The width offered, or, when none is, the width of both side by side.
    private static func width(_ proposal: ProposedViewSize, _ subviews: Subviews) -> CGFloat {
        if let width = proposal.width, width.isFinite {
            return width
        }
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        return ideal.reduce(0, +) + spacing * CGFloat(max(ideal.count - 1, 0))
    }
}

/// "See it on me": a small terracotta capsule on the occasion tag's row (`OccasionTryOnRow`), shown while there's a
/// try-on to offer (`TryOnModel.offersButton`). At the largest text sizes its words wrap, never cut short.
struct SeeItOnMeButton: View {
    let model: TryOnModel

    var body: some View {
        Button(action: model.send) {
            Label("See it on me", systemImage: "sparkles")
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.pill(.accent, compact: true))
        .accessibilityLabel("See it on me")
    }
}

#if DEBUG
#Preview("Large text") {
    VStack(alignment: .leading, spacing: 24) {
        ForEach([DynamicTypeSize.large, .accessibility2, .accessibility5], id: \.self) { size in
            OccasionTryOnLayout {
                Badge(text: Occasion.smartCasual.title, tint: Theme.tint(for: .smartCasual))
                Button {} label: {
                    Label("See it on me", systemImage: "sparkles")
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.pill(.accent, compact: true))
            }
            .dynamicTypeSize(size)
        }
    }
    .padding()
}
#endif
