import FitEngine
import SwiftUI

/// What a try-on has to show in the outfit's page, above the pieces: the wait, the picture, or why there is none.
/// Nothing while there's only "See it on me", which is pinned at the bottom of the screen (`TryOnBar`).
struct TryOnSection: View {
    let model: TryOnModel
    /// The width the page's content has, and the height of the screen's scrolling area: the picture is sized from
    /// them.
    let room: CGSize
    /// Closes the outfit screen, a sheet over the tabs, before going to Settings.
    let close: () -> Void

    var body: some View {
        switch model.state {
        case .offer:
            EmptyView()
        case .waiting:
            TryOnWait()
                .frame(maxWidth: .infinity, minHeight: 44)
                .card()
        case let .picture(picture, remaining, note):
            VStack(spacing: 8) {
                TryOnInPage(picture: picture, remaining: remaining, room: room, tryAgain: tryAgain)
                if let note {
                    TryOnPieceNote(text: note)
                }
                TryOnFeetNote(model: model)
            }
        case let .failed(failure):
            TryOnFailureCard(failure: failure, tryAgain: tryAgain, close: close) {
                TryOnFeetNote(model: model)
            }
        }
    }

    private func tryAgain() {
        model.run { await $0.seeItOnMe() }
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

/// A try-on's picture, as large as it fits: tapped, it opens full screen. On its bottom corners, what's left of the
/// month and "Try again".
struct TryOnPictureView: View {
    let picture: Data
    /// The most room it may take. Its size is worked out here, not left to the layout: a scroll view offers any
    /// height, and a picture taller than its share would take it.
    let room: CGSize
    /// How many try-ons are left this month, when the reply said: a kept picture has no count.
    var remaining: Int?
    let tryAgain: () -> Void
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
        if let image = UIImage(data: picture), let size = Self.fitted(image.size, in: room) {
            Button { isViewing = true } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width, height: size.height)
                    .clipShape(.rect(cornerRadius: Theme.cardRadius))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You, wearing this outfit")
            .accessibilityValue(remaining.map(Self.left) ?? "")
            .accessibilityHint("Opens the picture full screen")
            // Over the picture and not in its label: a button inside a button would open the picture too.
            .overlay(alignment: .bottom) { corners }
            .frame(maxWidth: .infinity)
            .fullScreenCover(isPresented: $isViewing) {
                PhotoViewer(picture: image, caption: "You, wearing this outfit")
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
            if TryOnModel.offersTryAgain(remaining: remaining) {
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
    /// Missing only in a preview without the tabs.
    @Environment(AppNavigation.self) private var navigation: AppNavigation?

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
            // The Settings tab. Its screens are plain links with no path to set, so "AI and privacy" and "Your
            // photo" are two taps from there; the card's words say where.
            Button("Open Settings") {
                close()
                navigation?.tab = .settings
            }
            .buttonStyle(.pill(.quiet))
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
            studio: Set(worn.filter(\.isShowingStudio).map(\.itemID))
        )
    }
}
