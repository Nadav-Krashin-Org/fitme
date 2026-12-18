import FitEngine
import SwiftData
import SwiftUI

/// View and edit a closet item. Changes are saved when leaving the screen.
struct ItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dependencies) private var dependencies
    @Environment(CaptureModel.self) private var capture
    let record: ItemRecord
    /// The item as edited so far. `item` reads it; `$editable.item` edits it.
    @State private var editable: EditableItem
    private var item: Item {
        editable.item
    }

    /// The owner's change to the colors, saved with the other edits (see `ColorEdit`).
    @State private var colorEdit = ColorEdit.unchanged
    @State private var isPickingColors = false
    @State private var isConfirmingDelete = false
    @State private var isDeleted = false
    @State private var isFindingOnline = false
    @State private var toast: Toast?
    /// The page the header shows when the piece has a back photo.
    @State private var photoSide = PhotoSide.front
    @Query private var profiles: [StyleProfileRecord]

    private enum PhotoSide {
        case front, back
    }

    /// The photo's square in the header.
    private static let photoSize: CGFloat = 240

    init(record: ItemRecord) {
        self.record = record
        _editable = State(initialValue: EditableItem(record.item))
    }

    var body: some View {
        Form {
            Section { header }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            // Its own row, below the photo it switches: a button in the header's row would never fire, since the
            // row gives its taps to "Outfits with this".
            Section {
                StudioPhotoControls(piece: record, place: .closet) { await capture.makeStudioPhoto(for: record) }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            // Its own row too, for the same reason.
            Section {
                BackPhotoControls(
                    record: record,
                    changes: dependencies.backPhotoChanges,
                    reader: dependencies.backReader
                )
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            // Its own row: a list gives a row's taps to the navigation link in it, so a button beside
            // "Outfits with this" never fires.
            Section { productMatch }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

            ItemEditorSections(
                item: $editable.item,
                editsSleeves: true,
                backLook: BackLookEdit(record: record, reader: dependencies.backReader)
            ) { isPickingColors = true }

            Section {
                Toggle("Available (not in the laundry)", isOn: $editable.item.isAvailable)
                    .tint(Theme.terracotta)
                // On the button, not the form: the dialog opens from the view it's attached to.
                Button("Delete item", role: .destructive) { isConfirmingDelete = true }
                    .confirmationDialog(
                        "Delete \(item.name.inSentence)?",
                        isPresented: $isConfirmingDelete,
                        titleVisibility: .visible
                    ) {
                        Button("Delete", role: .destructive) {
                            isDeleted = true
                            modelContext.delete(record)
                            dismiss()
                        }
                    }
            }
            .editorialRow()
        }
        .editorialCanvas()
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toast(toast) { toast = nil }
        .sheet(isPresented: $isFindingOnline) {
            FindOnlineView(
                brand: record.brand,
                itemDescription: item.name,
                wardrobe: profiles.first?.profile.preferences.wardrobe,
                apply: useProductPhoto
            )
        }
        .sheet(isPresented: $isPickingColors) {
            ItemColorPicker(item: item, isOwnerPick: colorEdit.isOwnerPick(on: record)) { edit in
                colorEdit = edit
                showColors()
            }
        }
        .onDisappear {
            // `Item ==` compares ids only, so save unconditionally rather than diffing.
            if !isDeleted {
                save()
            }
        }
        // A studio photo kept while the screen is open brings its colors, unless a pick waits here. So does a pick
        // saved on this piece's screen opened from inside this one (Outfits with this, then the piece).
        .onChange(of: record.colors) { showColors() }
        .onChange(of: record.ownerColors) { showColors() }
        // A back photo just added or replaced is shown; with it removed, the front is all there is.
        .onChange(of: record.backPhoto) { photoSide = record.backPhoto == nil ? .front : .back }
        // The back's look is the record's own, changed there by its rows and by a reading that lands: the copy
        // follows it, so "Outfits with this" counts it.
        .onChange(of: record.backLook) { editable.item.backLook = record.backLook }
    }

    private var header: some View {
        VStack(spacing: 16) {
            Group {
                if let back = record.backPhoto {
                    // Front and back, swiped between. The dots are white: on the light tile they need their backing.
                    TabView(selection: $photoSide) {
                        frontPhoto
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(item.name), front")
                            .padding(.bottom, 28)
                            .tag(PhotoSide.front)
                        BackPhotoImage(item: item, photo: back, size: Self.photoSize)
                            .padding(.bottom, 28)
                            .tag(PhotoSide.back)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .always))
                    .indexViewStyle(.page(backgroundDisplayMode: .always))
                    .frame(height: Self.photoSize + 52)
                } else {
                    frontPhoto
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.photoTile, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
            NavigationLink {
                OutfitsWithItemView(item: item)
            } label: {
                Label("Outfits with this", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill(.accent))
        }
    }

    private var frontPhoto: some View {
        ItemThumbnail(item: item, image: record.cutout, size: Self.photoSize, isFramed: record.cutout == nil)
    }

    private var productMatch: some View {
        ProductMatchCard(brand: record.brand, productURL: record.productURL) {
            // Keep edits made so far; the product's tags replace them only if the owner goes through with it.
            save()
            isFindingOnline = true
        }
    }

    private func useProductPhoto(_ photo: URL, from page: ProductPage) async throws {
        let change = try await capture.useProductPhoto(at: photo, from: page, for: record)
        editable.item = record.item
        toast = .productPhoto(from: page, isRetagged: change.taggingMessage == nil) {
            capture.restore(record, to: change.previous)
            // Undo puts back the colors saved before Find online; a pick made over the shop's photo would otherwise
            // be saved over them on leaving.
            colorEdit = .unchanged
            editable.item = record.item
        }
    }

    private func showColors() {
        editable.item.colors = colorEdit.colors(of: record)
    }

    private func save() {
        record.applyEdits(item)
        colorEdit.save(to: record)
        colorEdit = .unchanged
    }
}
