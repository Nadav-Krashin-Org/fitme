import FitEngine
import SwiftUI

/// A flat-lay of an outfit: the main pieces large on the left (top over bottom, or the one-piece), layers and shoes
/// smaller beside them, and the extras (bag, hat, scarf, belt, watch, jewelry) smallest on the right.
struct OutfitCollage: View {
    let outfit: Outfit
    /// Cutout photo for an item id, when one exists.
    var image: (String) -> Data? = { _ in nil }
    var height: CGFloat = 240
    /// The room above and below the pieces; a photo shown beside the flat-lay leaves the same.
    static let verticalPadding: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let sizes = ColumnSizes(
                height: height,
                mainPieces: mainPieces.count,
                hasSide: !sidePieces.isEmpty,
                extras: outfit.extras.count,
                fitting: proxy.size.width
            )
            HStack(alignment: .center, spacing: ColumnSizes.spacing) {
                VStack(spacing: -sizes.main * ColumnSizes.mainOverlap) {
                    ForEach(mainPieces) { piece(for: $0, size: sizes.main) }
                }
                if !sidePieces.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(sidePieces) { piece(for: $0, size: sizes.side) }
                    }
                }
                if !outfit.extras.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(outfit.extras) { piece(for: $0, size: sizes.extra) }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(height: height)
        .padding(.vertical, Self.verticalPadding)
        .background(Theme.photoBackdrop, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// How large each column's pieces are drawn: the main pieces fill the height between them, up to three layers and
    /// shoes fill it beside them, and the extras beside those: up to four at one size, and more of them smaller, so
    /// six (one of each kind) still fit the height. When the three columns would be wider than the collage (a dress
    /// with a jacket and a bag on a narrow phone), all shrink together.
    struct ColumnSizes: Equatable {
        static let spacing: CGFloat = 4
        /// The top overlaps the trousers a little, as in a flat-lay.
        static let mainOverlap: CGFloat = 0.05 / 1.05

        let main: CGFloat
        let side: CGFloat
        let extra: CGFloat

        init(height: CGFloat, mainPieces: Int, hasSide: Bool, extras: Int, fitting width: CGFloat) {
            let hasExtras = extras > 0
            let main = height / CGFloat(max(mainPieces, 1)) * 1.05
            let side = height / 3.1
            let extra = height / max(4.4, CGFloat(extras))
            let pieces = main + (hasSide ? side : 0) + (hasExtras ? extra : 0)
            let gaps = Self.spacing * CGFloat((hasSide ? 1 : 0) + (hasExtras ? 1 : 0))
            let scale = min(1, max(0, width - gaps) / pieces)
            self.main = main * scale
            self.side = side * scale
            self.extra = extra * scale
        }
    }

    /// The shirt, then the tee under it when there is one, then the trousers.
    private var mainPieces: [Item] {
        [outfit.top ?? outfit.onePiece, outfit.innerTop, outfit.bottom].compactMap(\.self)
    }

    private var sidePieces: [Item] {
        [outfit.outerwear, outfit.midLayer, outfit.shoes].compactMap(\.self)
    }

    private func piece(for item: Item, size: CGFloat) -> some View {
        let photo = image(item.id)
        return ItemThumbnail(item: item, image: photo, size: size, isFramed: photo == nil)
    }
}

/// A suggested outfit: its flat-lay, what it is, and the actions that teach FitMe your taste.
struct OutfitCard: View {
    let outfit: ScoredOutfit
    var image: (String) -> Data? = { _ in nil }
    /// The stylist's one-line reason, when this card is one of its picks.
    var reason: String?
    /// What the user said that counted for this outfit ("Favored for its relaxed fit").
    var tasteNote: String?
    /// A mid layer cut looser than the jacket over it (`StyleSummary.layerNote`).
    var layerNote: String?
    /// Why the outfit wasn't offered, when it was swapped in anyway (`ScoredOutfit.forcedReasons`): its clothes',
    /// then its extras'.
    var forcedNotes: [String] = []
    var isSaved = false
    /// Today's wear of this outfit, when it's what the user is wearing: a photo of them in it can be kept with it.
    var wornToday: WearEntry?
    var onToggleSave: () -> Void = {}
    var onDismiss: (() -> Void)?
    /// Logs the outfit as worn today, or takes that back when it already is.
    var onWear: () -> Void = {}
    /// Opens the outfit's pieces in detail.
    var onOpen: (() -> Void)?
    var openLabel = "See every piece"
    /// The engine's rating for today. Off where the outfit may be for another day (the stylist chat's).
    var showsRating = true
    @State private var isConfirmingTakeBack = false

    private var isWorn: Bool {
        wornToday != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OutfitLook(outfit: outfit.outfit, image: image, onOpen: onOpen)

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.title(for: outfit.outfit))
                        .font(Theme.title(18))
                        .foregroundStyle(Theme.ink)
                    OutfitPiecesCaption(outfit: outfit.outfit)
                    if let tasteNote {
                        Label(tasteNote, systemImage: "checkmark.circle")
                            .font(.footnote)
                            .foregroundStyle(Theme.sageInk)
                            .padding(.top, 2)
                    }
                    if let onOpen {
                        Button(openLabel, action: onOpen)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.terracotta)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                if showsRating {
                    Text(outfit.matchTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.butterInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Theme.butter, in: .capsule)
                }
            }

            // Below the rating's column, so at large text sizes it wraps over the card's whole width.
            if let layerNote {
                LayerNoteLine(text: layerNote)
            }
            ForEach(forcedNotes, id: \.self) { ForcedNoteLine(text: $0) }

            if let reason {
                // A reason in Hebrew reads from the right, with the sparkle on its right. The full-width frame is
                // inside the override, or the card's leading stack would keep the line on the left.
                Label {
                    Text(reason).font(.callout).foregroundStyle(Theme.ink)
                } icon: {
                    Image(systemName: "sparkles").foregroundStyle(Theme.terracotta)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutDirection(following: reason)
            }

            HStack(spacing: 10) {
                CircleIconButton(
                    symbol: "heart",
                    label: isSaved ? "Unsave" : "Save",
                    isOn: isSaved,
                    action: onToggleSave
                )
                if let onDismiss {
                    CircleIconButton(symbol: "xmark", label: "Not for me", action: onDismiss)
                }
                Spacer()
                Button {
                    // Taking a wear back deletes the photo kept with it, so that asks first.
                    if wornToday?.hasPhoto != true {
                        onWear()
                    } else {
                        isConfirmingTakeBack = true
                    }
                } label: {
                    Label(isWorn ? "Wearing today" : "Wear this", systemImage: isWorn ? "checkmark" : "tshirt")
                }
                .buttonStyle(.pill(isWorn ? .quiet : .primary))
                .accessibilityHint(isWorn ? "Tap to take it back" : "Logs it as today's outfit")
            }
            if let wornToday {
                WearPhotoButton(entry: wornToday)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .card()
        .takeBackConfirmation(isPresented: $isConfirmingTakeBack, action: onWear)
    }

    /// "Navy crewneck sweater with beige chinos": the two pieces that define the outfit.
    static func title(for outfit: Outfit) -> String {
        let main = [outfit.top ?? outfit.onePiece, outfit.bottom].compactMap(\.self).map(\.name)
        guard let first = main.first else { return "Outfit" }
        return main.dropFirst().reduce(first) { "\($0) with \($1.lowercased())" }
    }

    /// The supporting clothes, if any: "Charcoal overcoat · Black chelsea boots". Of two tops the one worn under
    /// comes first: the title names the one over it.
    static func supportingPieces(for outfit: Outfit) -> String? {
        let pieces = [outfit.innerTop, outfit.outerwear, outfit.midLayer, outfit.shoes].compactMap(\.self).map(\.name)
        return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }

    /// How many extras the caption names before it counts the rest.
    static let namedExtras = 3

    /// The extras, if any: "With navy canvas tote and brown leather belt". The first three are named, in the order
    /// the outfit's detail lists them (bag, hat, scarf, belt, watch, jewelry), and the rest counted: "With navy
    /// canvas tote, grey wool beanie, brown leather belt, and 2 more".
    static func finishingTouches(for outfit: Outfit) -> String? {
        guard !outfit.extras.isEmpty else { return nil }
        let named = outfit.extras.prefix(namedExtras).map { $0.name.lowercased() }
        let more = outfit.extras.count - named.count
        // The app's text is English, so the list is too, whatever the phone's language.
        return "With " + (named + (more > 0 ? ["\(more) more"] : []))
            .formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }
}

extension View {
    /// Asked before a wear that has a photo is taken back: the photo goes with it.
    func takeBackConfirmation(isPresented: Binding<Bool>, action: @escaping () -> Void) -> some View {
        confirmationDialog("Didn't wear it?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Remove the wear and its photo", role: .destructive, action: action)
        } message: {
            Text("The photo of you in this outfit is deleted with it.")
        }
    }
}

/// A mid layer cut looser than the jacket over it, under an outfit's pieces. It informs rather than praises, so it
/// doesn't wear a taste note's green checkmark.
struct LayerNoteLine: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "info.circle")
                .accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Why an outfit swapped in from "Not for today" wasn't offered: on its card and in its detail.
struct ForcedNoteLine: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "exclamationmark.circle")
                .accessibilityHidden(true)
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkMuted)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Under an outfit's title: its supporting clothes, then its extras.
struct OutfitPiecesCaption: View {
    let outfit: Outfit

    var body: some View {
        ForEach(
            [OutfitCard.supportingPieces(for: outfit), OutfitCard.finishingTouches(for: outfit)].compactMap(\.self),
            id: \.self
        ) { line in
            Text(line)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }
}

#if DEBUG
#Preview {
    let items = PreviewData.items
    let outfit = Outfit(items: [items[0], items[2], items[4], items[6]])
    ScrollView {
        OutfitCard(
            outfit: ScoredOutfit(
                outfit: outfit,
                breakdown: OutfitScorer().score(outfit, context: OutfitContext(occasion: .casual))
            ),
            reason: "The denim jacket echoes the jeans and keeps it relaxed.",
            isSaved: true,
            onDismiss: {}
        )
        .padding()
    }
    .editorialCanvas()
    .environment(\.dependencies, .preview())
}
#endif
