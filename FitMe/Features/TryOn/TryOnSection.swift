import FitEngine
import SwiftUI

/// What a try-on has to show in the outfit's page, above the pieces: the wait, the picture, or why there is none.
/// Nothing while there's only the button, which is pinned at the bottom of the screen (`TryOnBar`).
struct TryOnSection: View {
    let model: TryOnModel
    let style: TryOnStyle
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
            // In "On me" the wait is where the picture will be.
            if style == .a {
                TryOnWait()
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .card()
            }
        case let .picture(picture, remaining):
            if style == .a {
                TryOnInPage(picture: picture, remaining: remaining, room: room)
            }
        case let .failed(failure):
            TryOnFailureCard(failure: failure, close: close)
        }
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

/// A try-on's picture, as large as it fits: tapped, it opens full screen.
struct TryOnPictureView: View {
    let picture: Data
    /// The most room it may take. Its size is worked out here, not left to the layout: a scroll view offers any
    /// height, and a picture taller than its share would take it.
    let room: CGSize
    /// Said on the picture's bottom-left corner.
    var badge: String?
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
                    .overlay(alignment: .bottomLeading) {
                        if let badge {
                            Text(badge)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                // Dark whatever the app's appearance: it sits on a photo, not on the page.
                                .background(.ultraThinMaterial, in: .capsule)
                                .environment(\.colorScheme, .dark)
                                .padding(10)
                        }
                    }
                    .frame(width: size.width, height: size.height)
                    .clipShape(.rect(cornerRadius: Theme.cardRadius))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You, wearing this outfit")
            .accessibilityValue(badge ?? "")
            .accessibilityHint("Opens the picture full screen")
            .fullScreenCover(isPresented: $isViewing) {
                PhotoViewer(picture: image, caption: "You, wearing this outfit")
            }
        }
    }
}

/// Why there's no picture, the same way for every reason: a symbol, what happened in a few words, the explanation,
/// what can be done, and what's left of the month when the answer said. "Try again" isn't here: it's the pinned
/// button.
struct TryOnFailureCard: View {
    let failure: TryOnFailure
    let close: () -> Void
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
            ForEach(failure.actions.filter { $0 != .tryAgain }, id: \.self) { action in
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
            EmptyView()
        case .addPhoto:
            photoLink("Add your photo")
        case .changePhoto:
            photoLink("Change your photo")
        case .openSettings:
            Button("Open Settings") {
                close()
                navigation?.tab = .settings
            }
            .buttonStyle(.pill(.quiet))
        }
    }

    private func photoLink(_ title: String) -> some View {
        NavigationLink(title) { BodyPhotoView() }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.terracotta)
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
