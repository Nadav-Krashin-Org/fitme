import SwiftUI

/// A try-on's picture full screen: pinched or double-tapped to look closer, and saved to Photos.
struct TryOnViewer: View {
    static let caption = "You, wearing this outfit"
    /// How long "Saved to Photos" stays up.
    static let savedShownFor = Duration.seconds(2)

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// The picture's bytes as the reply brought them: what's saved.
    let picture: Data
    @State private var saving: TryOnSaveModel

    init(picture: Data, saver: any PhotoSaving) {
        self.picture = picture
        _saving = State(initialValue: TryOnSaveModel(picture: picture, saver: saver))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let image = UIImage(data: picture) {
                    ZoomableImage(image: image, label: Self.caption)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .editorialCanvas()
            .overlay(alignment: .bottom) {
                if saving.state == .saved {
                    SavedNote()
                        .padding(.bottom, 16)
                        .transition(.opacity)
                        // A pinch that starts on it still zooms the picture.
                        .allowsHitTesting(false)
                }
            }
            // Under the picture and not in the bottom toolbar, where iOS shows the icon alone in a circle.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    Task { await saving.save() }
                } label: {
                    Label("Save to Photos", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill())
                .disabled(saving.state == .saving)
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 10)
            }
            .animation(.easeInOut(duration: 0.2), value: saving.state)
            .navigationTitle(Self.caption)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: saving.state) {
                guard saving.state == .saved else { return }
                AccessibilityNotification.Announcement("Saved to Photos").post()
                // Cut short when the viewer closes: then nothing is left to say it on anyway.
                try? await Task.sleep(for: Self.savedShownFor)
                saving.confirmationShown()
            }
            .alert("FitMe can't save to Photos", isPresented: alert(for: .denied)) {
                Button("Open Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settings)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow adding photos for FitMe in Settings.")
            }
            .alert("Couldn't save to Photos", isPresented: alert(for: .failed)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The picture couldn't be saved. Try again.")
            }
        }
    }

    /// Up while the save is in `state`; closing it, by either button, goes back to the button.
    private func alert(for state: TryOnSaveModel.State) -> Binding<Bool> {
        Binding(
            get: { saving.state == state },
            set: { isUp in
                if !isUp {
                    saving.alertClosed()
                }
            }
        )
    }
}

/// "Saved to Photos", over the picture's bottom for a moment.
private struct SavedNote: View {
    var body: some View {
        Label("Saved to Photos", systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: .capsule)
    }
}

#if DEBUG
#Preview {
    // The app's own example of an invented person, never a photo of anyone.
    TryOnViewer(
        picture: UIImage(named: BodyPhotoMistake.goodPicture)?.jpegData(compressionQuality: 0.9) ?? Data(),
        saver: FakePhotoSaver()
    )
}
#endif
