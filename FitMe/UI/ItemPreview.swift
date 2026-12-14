import FitEngine
import SwiftUI

/// A piece up close, shown while pressing and holding it: its picture large and its name. Where the piece is held
/// can add its details and a line about it there (a packed piece's planned days).
struct ItemPreview: View {
    let item: Item
    let image: Data?
    /// The piece's colors, dress code, warmth and fit in words (`OutfitDetailView.details(of:)`).
    var details: String?
    /// A line about the piece where it's held, with its symbol.
    var note: (text: String, symbol: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ItemThumbnail(item: item, image: image, size: 280)
            Text(item.name)
                .font(Theme.title(20))
                .foregroundStyle(Theme.ink)
            if let details {
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
            if let note {
                Label(note.text, systemImage: note.symbol)
                    .font(.footnote)
                    .foregroundStyle(Theme.ink)
            }
        }
        .padding(16)
        .frame(width: 312, alignment: .leading)
        .background(Theme.card)
    }
}

extension View {
    /// Press and hold for the piece up close, with what a tap would do offered under it: a menu needs an action, or
    /// SwiftUI shows neither the menu nor the preview. A closet piece opens its screen; a staple to buy opens its
    /// examples.
    func itemPreview(
        _ item: Item,
        image: Data?,
        action title: String = "Open",
        systemImage: String = "arrow.right.circle",
        perform action: @escaping () -> Void
    ) -> some View {
        contextMenu {
            Button(title, systemImage: systemImage, action: action)
        } preview: {
            ItemPreview(item: item, image: image)
        }
    }
}
