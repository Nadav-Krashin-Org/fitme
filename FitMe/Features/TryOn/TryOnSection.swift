import FitEngine
import SwiftUI

/// "See it on me" on an outfit: the button, the wait, the picture or why there is none.
struct TryOnSection: View {
    let model: TryOnModel
    /// The outfit shown now and its pieces' pictures.
    let inputs: TryOnInputs
    /// Closes the outfit screen, a sheet over the tabs, before going to Settings.
    let close: () -> Void
    /// Missing only in a preview without the tabs.
    @Environment(AppNavigation.self) private var navigation: AppNavigation?
    @State private var isViewing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.state {
            case .offer:
                Button("See it on me") { model.run { await $0.seeItOnMe() } }
                    .buttonStyle(.pill(.accent))
                    .frame(maxWidth: .infinity)
            case .waiting:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Dressing you… about 15 seconds")
                        .foregroundStyle(Theme.inkMuted)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityElement(children: .combine)
            case let .picture(picture, remaining):
                self.picture(picture, remaining: remaining)
            case let .failed(failure):
                Text(failure.message)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                action(failure.action)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        // Again every time the outfit, a piece's picture or the screen coming back into view may have changed what
        // there is to show; the model skips what hasn't changed.
        .task(id: inputs) { await model.show(inputs) }
        // Try-on's own question. It closes only by its two buttons.
        .sheet(isPresented: Binding(get: { model.isAskingPermission }, set: { _ in })) {
            TryOnConsentView(
                canAllow: model.canAllow,
                onAllow: { model.run { await $0.allow() } },
                onDecline: model.decline
            )
        }
    }

    @ViewBuilder
    private func picture(_ picture: Data, remaining: Int?) -> some View {
        if let image = UIImage(data: picture) {
            Button { isViewing = true } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 14))
                    .frame(maxWidth: .infinity, maxHeight: 460)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You, wearing this outfit")
            .accessibilityHint("Opens the picture full screen")
            .fullScreenCover(isPresented: $isViewing) {
                PhotoViewer(picture: image, caption: "You, wearing this outfit")
            }
        }
        if let remaining {
            Text("\(remaining) of \(TryOnModel.monthly) left this month")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
        // Quiet: it makes another picture, which counts again.
        Button("Try again") { model.run { await $0.seeItOnMe() } }
            .buttonStyle(.pill(.quiet))
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func action(_ action: TryOnFailure.Action?) -> some View {
        switch action {
        case .tryAgain:
            Button("Try again") { model.run { await $0.seeItOnMe() } }
                .buttonStyle(.pill(.quiet))
        case .addPhoto:
            NavigationLink("Add your photo") { BodyPhotoView() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.terracotta)
        case .openSettings:
            Button("Open Settings") {
                close()
                navigation?.tab = .settings
            }
            .buttonStyle(.pill(.quiet))
        case nil:
            EmptyView()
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
