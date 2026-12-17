import FitEngine
import SwiftUI

/// Try-on in the outfit's page, right under the collage: "See it on me" (with the line about feet beside it when it
/// applies), then the wait, the picture, or why there is none, in the same place.
struct TryOnSection: View {
    let model: TryOnModel
    /// The outfit and its pieces' pictures as the page shows them now: a picture kept over a failure shows only for
    /// the very ones it was drawn from (`TryOnModel.fallback(for:)`), even before the model is told of an edit.
    let inputs: TryOnInputs
    /// The width the page's content has, and the height of the screen's scrolling area: the picture is sized from
    /// them.
    let room: CGSize
    /// Closes the outfit screen, a sheet over the tabs, before going to Settings.
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far the offer's row rises into the page's gap above it: less than the gap plus the collage's bottom
    /// margin (18 + `OutfitCollage.verticalPadding`), so 10 points stay between the button and the pieces.
    static let offerPullUp: CGFloat = 20

    static let feetNote = "Your feet are cut off in your photo, so the shoes will be guessed."

    /// Whether "See it on me" shows under the collage: for the first try-on of an outfit alone. Once there's a wait, a
    /// picture or a failure it's gone: "Try again" is on the picture and in the failure's card, beside what it's
    /// about.
    static func showsButton(for state: TryOnModel.State) -> Bool {
        state == .offer
    }

    /// Whether a try-on can be sent from what's on screen: "See it on me", the picture's "Try again" or the failure
    /// card's.
    static func sends(_ state: TryOnModel.State) -> Bool {
        switch state {
        case .offer: true
        case .waiting: false
        case let .picture(_, remaining, _): TryOnModel.offersTryAgain(remaining: remaining)
        case let .failed(failure): failure.canTryAgain
        }
    }

    /// The line about feet, wherever a try-on can be sent from and the shoes will be guessed
    /// (`TryOnModel.guessesShoes`): beside "See it on me", under the picture, in the failure's card.
    static func note(for state: TryOnModel.State, guessesShoes: Bool) -> String? {
        guessesShoes && sends(state) ? feetNote : nil
    }

    /// The picture in the page: the one shown, the one a "Try again" on it is redrawing (`TryOnModel.redrawing`),
    /// kept where it was, dimmed, under the wait, or the one that "Try again" began from, back over its failure
    /// (`TryOnModel.fallback`).
    struct ShownPicture: Equatable {
        let picture: Data
        let remaining: Int?
        let note: String?
        let isRedrawing: Bool
        /// Why the "Try again" on it gave no picture: said in a line under it, in the notes' place.
        var failure: TryOnFailure?

        /// "Try again" on its corner: as the failure offers it, when there is one, or while the month isn't used.
        var canTryAgain: Bool {
            failure.map(\.canTryAgain) ?? TryOnModel.offersTryAgain(remaining: remaining)
        }
    }

    static func shownPicture(
        _ state: TryOnModel.State,
        redrawing: TryOnModel.State?,
        fallback: TryOnModel.State? = nil
    ) -> ShownPicture? {
        switch (state, redrawing, fallback) {
        case let (.picture(picture, remaining, note), _, _):
            ShownPicture(picture: picture, remaining: remaining, note: note, isRedrawing: false)
        case let (.waiting, .picture(picture, remaining, note)?, _):
            ShownPicture(picture: picture, remaining: remaining, note: note, isRedrawing: true)
        // What's left of the month is the failure's: a refusal that didn't count says so, and none are left once
        // the month is used, though the proxy gave no count then.
        case let (.failed(failure), _, .picture(picture, _, _)?):
            ShownPicture(
                picture: picture,
                remaining: failure.resetsOn == nil ? failure.remaining : 0,
                note: nil,
                isRedrawing: false,
                failure: failure
            )
        default: nil
        }
    }

    var body: some View {
        let shown = Self.shownPicture(model.state, redrawing: model.redrawing, fallback: model.fallback(for: inputs))
        if shown != nil || model.state.isFailure {
            // A "Try again" on the picture and what ends it are the only changes animated here: the picture dims in
            // place, then the new one fades in over it, or it comes back with the failure's line under it, or the
            // failure's card fades in. Everything else is as it was.
            VStack(spacing: 0) {
                if let shown {
                    picture(shown)
                } else if case let .failed(failure) = model.state {
                    TryOnFailureCard(failure: failure, tryAgain: model.send, close: close) {
                        TryOnFeetNote(model: model)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.35), value: model.redrawing != nil)
        } else {
            offerOrWait
        }
    }

    /// The picture, with the line about a piece drawn wrong and the one about feet under it. Under a redraw both lines
    /// keep their room, unseen, so nothing under them moves. Back over a failed redraw, the failure's line takes the
    /// piece's line's place.
    private func picture(_ shown: ShownPicture) -> some View {
        VStack(spacing: 8) {
            TryOnInPage(
                picture: shown.picture,
                remaining: shown.remaining,
                room: room,
                isRedrawing: shown.isRedrawing,
                canTryAgain: shown.canTryAgain,
                tryAgain: model.send
            )
            if let failure = shown.failure {
                TryOnFailureLine(failure: failure, close: close)
                    .transition(.opacity)
            } else if let note = shown.note {
                TryOnPieceNote(text: note)
                    .opacity(shown.isRedrawing ? 0 : 1)
                    .accessibilityHidden(shown.isRedrawing)
            }
            TryOnFeetNote(model: model, saysIt: shown.isRedrawing ? model.redrawingSaysFeet : nil)
                .opacity(shown.isRedrawing ? 0 : 1)
                .accessibilityHidden(shown.isRedrawing)
        }
    }

    @ViewBuilder private var offerOrWait: some View {
        switch model.state {
        case .offer:
            // One row under the collage, never over it (Nadav: the capsule "seems like it hides some dress
            // items"): the line about feet on the left when it applies, the button on the right. No row at all
            // while another screen's try-on of the outfit is on its way.
            // When the line and the button don't fit side by side (a narrow phone, a large text size), the line
            // takes the whole width and the button goes under it, rather than the line squeezed to a few letters.
            if model.offersButton {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        TryOnFeetNote(model: model, alignment: .leading)
                        Spacer(minLength: 0)
                        SeeItOnMeButton(model: model)
                    }
                    VStack(alignment: .trailing, spacing: 8) {
                        TryOnFeetNote(model: model, alignment: .leading)
                        SeeItOnMeButton(model: model)
                    }
                }
                // Closer to the collage and to what's under it (Nadav: too much space between them). Up into the
                // collage's own bottom margin only: its pieces end `OutfitCollage.verticalPadding` above its edge,
                // so the button stays clear of them.
                .padding(.top, -Self.offerPullUp)
                .padding(.bottom, -8)
            }
        case .waiting:
            TryOnWait()
                .frame(maxWidth: .infinity, minHeight: 44)
                .card()
        case .picture, .failed:
            // In `body`, with the picture under a redraw.
            EmptyView()
        }
    }
}

/// "See it on me", small: a capsule at its own size under the collage, shown while there's a try-on to offer
/// (`TryOnModel.offersButton`).
struct SeeItOnMeButton: View {
    let model: TryOnModel

    var body: some View {
        Button(action: model.send) {
            Label("See it on me", systemImage: "sparkles")
                // With the pill's own padding, the 44 points a finger needs.
                .frame(minHeight: 22)
        }
        .buttonStyle(.pill(.accent))
        .fixedSize()
        .accessibilityLabel("See it on me")
    }
}

/// The line about feet cut off in the photo, when it applies to what's on screen (`TryOnSection.note`).
struct TryOnFeetNote: View {
    let model: TryOnModel
    /// Centered under a picture or in a card; leading beside "See it on me".
    var alignment = HorizontalAlignment.center
    /// Whether it's said, when not from what's on screen: under a redraw, as it was when the redraw began, for its
    /// room (`TryOnModel.redrawingSaysFeet`).
    var saysIt: Bool?

    var body: some View {
        if saysIt ?? (TryOnSection.note(for: model.state, guessesShoes: model.guessesShoes) != nil) {
            Text(TryOnSection.feetNote)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(alignment == .leading ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        }
    }
}

/// Under a picture with a piece drawn wrong or left out, which piece (`TryOnPictureNote`): a quiet line like the one
/// about feet, not a warning. The symbol is decoration: the words say it all.
struct TryOnPieceNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.circle")
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkMuted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// "Dressing you": the wait for a try-on.
struct TryOnWait: View {
    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Dressing you… about 15 seconds")
                .foregroundStyle(Theme.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A try-on's picture, as large as it fits: tapped, it opens full screen to zoom in and save (`TryOnViewer`). On its
/// bottom corners, what's left of the month and "Try again".
struct TryOnPictureView: View {
    let picture: Data
    /// The size it's shown at, from its own (`TryOnInPage.size`). Worked out, not left to the layout: a scroll view
    /// offers any height, and a picture taller than its share would take it.
    let size: (CGSize) -> CGSize?
    /// How many try-ons are left this month, when the reply said: a kept picture has no count.
    var remaining: Int?
    /// A "Try again" on it is on its way: dimmed, under the wait, with nothing on it to tap.
    var isRedrawing = false
    /// Whether "Try again" is on it, when not from the count: back over a failure, as the failure offers it.
    var canTryAgain: Bool?
    let tryAgain: () -> Void
    @Environment(\.dependencies) private var dependencies
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isViewing = false

    static func left(_ remaining: Int) -> String {
        "\(remaining) of \(TryOnModel.monthly) left this month"
    }

    /// `picture` scaled to fit in `room`, keeping its shape. Nil when either has no size.
    static func fitted(_ picture: CGSize, in room: CGSize) -> CGSize? {
        guard picture.width > 0, picture.height > 0, room.width > 0, room.height > 0 else { return nil }
        let scale = min(room.width / picture.width, room.height / picture.height)
        return CGSize(width: picture.width * scale, height: picture.height * scale)
    }

    var body: some View {
        if let image = UIImage(data: picture), let size = size(image.size) {
            Button { isViewing = true } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width, height: size.height)
                    .opacity(isRedrawing ? 0.45 : 1)
                    .blur(radius: isRedrawing && !reduceMotion ? 6 : 0)
                    .clipShape(.rect(cornerRadius: Theme.cardRadius))
                    // A new picture fades in over the one it replaces, in the same frame.
                    .id(picture)
                    .transition(.opacity)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!isRedrawing)
            .accessibilityHidden(isRedrawing)
            .accessibilityLabel(TryOnViewer.caption)
            .accessibilityValue(remaining.map(Self.left) ?? "")
            .accessibilityHint("Opens the picture full screen")
            // Over the picture and not in its label: a button inside a button would open the picture too.
            .overlay(alignment: .bottom) {
                corners
                    .opacity(isRedrawing ? 0 : 1)
                    .allowsHitTesting(!isRedrawing)
                    .accessibilityHidden(isRedrawing)
            }
            .overlay {
                if isRedrawing {
                    TryOnWait()
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(.regularMaterial, in: .capsule)
                        .padding(.horizontal, 12)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .fullScreenCover(isPresented: $isViewing) {
                TryOnViewer(picture: picture, saver: dependencies.photoSaver)
            }
        }
    }

    /// The count on the left and "Try again" on the right, dark whatever the app's appearance: they sit on a photo,
    /// not on the page.
    private var corners: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if let remaining {
                Text(Self.left(remaining))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .modifier(OnPictureCapsule())
                    .padding([.leading, .bottom], 10)
                    // The picture says it as its value, and a tap here still opens the picture.
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            Spacer(minLength: 0)
            if canTryAgain ?? TryOnModel.offersTryAgain(remaining: remaining) {
                Button(action: tryAgain) {
                    Label("Try again", systemImage: "arrow.clockwise")
                        .lineLimit(1)
                        .fixedSize()
                        .modifier(OnPictureCapsule())
                        // The capsule alone takes the tap: one just beside it opens the picture.
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Makes another picture, which counts as one of this month's try-ons")
                .padding([.trailing, .bottom], 10)
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// White footnote text on a translucent dark capsule: how the count and "Try again" sit on a try-on's picture. At
/// least 44 points tall, the least a finger can hit: "Try again" is tapped on the capsule itself, and the count
/// beside it is as tall.
private struct OnPictureCapsule: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.footnote.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(.ultraThinMaterial, in: .capsule)
    }
}

/// Why there's no picture, the same way for every reason: a symbol, what happened in a few words, the explanation,
/// what can be done, and what's left of the month when the answer said.
struct TryOnFailureCard<Note: View>: View {
    let failure: TryOnFailure
    let tryAgain: () -> Void
    let close: () -> Void
    /// Said over "Try again", when there is one: the line about feet.
    @ViewBuilder let note: Note

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: failure.symbol)
                .font(.title3)
                .foregroundStyle(Theme.terracotta)
                .accessibilityHidden(true)
            Text(failure.title)
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text(failure.message)
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if failure.canTryAgain {
                note
            }
            ForEach(failure.actions, id: \.self) { action in
                button(for: action)
            }
            if let remaining = failure.remaining {
                Text(TryOnPictureView.left(remaining))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .frame(maxWidth: .infinity)
        .card()
    }

    @ViewBuilder
    private func button(for action: TryOnFailure.Action) -> some View {
        switch action {
        case .tryAgain:
            Button("Try again", action: tryAgain)
                .buttonStyle(.pill(.accent))
        case .openSettings:
            TryOnSettingsButton(close: close)
        }
    }
}

extension TryOnInputs {
    /// The outfit with each piece's picture as a try-on sends it: the cutout the closet shows, which is the studio
    /// photo once there is one. Never the photo the piece was cut from: that can show whoever wore it.
    init(outfit: Outfit, records: [String: ItemRecord]) {
        let worn = outfit.wearingOrder.compactMap { records[$0.id] }
        self.init(
            outfit: outfit,
            pictures: Dictionary(
                worn.compactMap { record in record.cutout.map { (record.itemID, $0) } },
                uniquingKeysWith: { first, _ in first }
            ),
            kinds: Dictionary(
                worn.map { ($0.itemID, TryOnPictureKind(of: $0)) },
                uniquingKeysWith: { first, _ in first }
            )
        )
    }
}
