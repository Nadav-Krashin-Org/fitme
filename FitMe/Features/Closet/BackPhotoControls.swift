import CryptoKit
import FitEngine
import SwiftUI

/// The item screen's row for the photo of a piece's back: add one from the camera or the library, then replace or
/// remove it.
struct BackPhotoControls: View {
    let record: ItemRecord
    @State private var editor: BackPhotoEditor
    @State private var isChoosingSource = false
    @State private var isConfirmingRemoval = false

    init(record: ItemRecord, changes: BackPhotoChanges, reader: BackPhotoReader) {
        self.record = record
        _editor = State(initialValue: BackPhotoEditor(changes: changes, reader: reader))
    }

    var body: some View {
        // The dialogs on the control that opens them: they open from the view they're attached to.
        control
            .photoSource(
                isPresented: $isChoosingSource,
                title: "A photo of the back",
                message: record.category.isSeenFromBehind
                    ? "Claude reads the back's pattern, so outfits count it. Colors still go by the front."
                    // An extra's back isn't counted or read.
                    : "It's shown beside the front on this screen. Outfits and colors still go by the front."
            ) { picked in
                editor.replace(on: record) {
                    try await picked.prepared(shot: WearPhoto.prepared, file: WearPhoto.prepared)
                }
            }
            .confirmationDialog(
                "Remove the back photo?",
                isPresented: $isConfirmingRemoval,
                titleVisibility: .visible
            ) {
                Button("Remove back photo", role: .destructive) { editor.remove(from: record) }
            } message: {
                Text("FitMe's copy is deleted. A photo in your library stays there.")
            }
            .alert(editor.problem?.title ?? "", isPresented: isShowingProblem, presenting: editor.problem) { _ in
            } message: {
                Text($0.message)
            }
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var control: some View {
        if record.backPhoto == nil {
            Button("Add back photo", systemImage: "camera") { isChoosingSource = true }
                .buttonStyle(.pill(.quiet))
        } else {
            Menu {
                Button("Replace back photo", systemImage: "arrow.triangle.2.circlepath") { isChoosingSource = true }
                Button("Remove back photo", systemImage: "trash", role: .destructive) { isConfirmingRemoval = true }
            } label: {
                Label("Back photo", systemImage: "photo")
            }
            .menuStyle(.button)
            .buttonStyle(.pill(.quiet))
            .accessibilityHint("Replace or remove the photo of the back")
        }
    }

    private var isShowingProblem: Binding<Bool> {
        Binding(get: { editor.problem != nil }, set: {
            if !$0 {
                editor.problem = nil
            }
        })
    }
}

/// The back photo in the item screen's header, fitted into the same square as the front.
struct BackPhotoImage: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(\.displayScale) private var displayScale
    let item: Item
    let photo: Data
    let size: CGFloat

    var body: some View {
        Group {
            // Decoded no larger than shown: a back photo is a camera photo, not a small cutout.
            if let image = dependencies.thumbnails.image(
                for: Self.cacheKey(for: photo, of: item),
                data: photo,
                maxPixels: Int(size * displayScale)
            ) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: size * 0.08))
            } else {
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("\(item.name), back")
    }

    /// The thumbnail cache keeps a decoded picture under its key, which must change with the photo: by its content,
    /// since a replacement can be exactly as long as the photo it replaces.
    nonisolated static func cacheKey(for photo: Data, of item: Item) -> String {
        let digest = SHA256.hash(data: photo).map { String(format: "%02x", $0) }.joined()
        return "\(item.id)-back-\(digest)"
    }
}
