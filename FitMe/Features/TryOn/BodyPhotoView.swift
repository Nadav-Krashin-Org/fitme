import PhotosUI
import SwiftUI

/// The photo of the user that try-ons are drawn from: how to take it, the checks on the one picked, and the one
/// that's kept, to replace or delete.
struct BodyPhotoView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(AIConsentModel.self) private var consent
    @State private var model: BodyPhotoModel?

    var body: some View {
        ScrollView {
            if let model {
                BodyPhotoContent(model: model)
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 20)
                    .padding(.bottom, 32)
            }
        }
        .background(Theme.canvas)
        .tint(Theme.terracotta)
        .navigationTitle("Your photo")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if model == nil {
                model = BodyPhotoModel(store: dependencies.bodyPhoto, consent: consent)
            }
            model?.load()
        }
    }
}

private struct BodyPhotoContent: View {
    let model: BodyPhotoModel
    @State private var isTakingPhoto = false
    @State private var isPickingPhoto = false
    @State private var picked: PhotosPickerItem?
    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch model.state {
            case .tips:
                BodyPhotoTips()
                sources
                    .disabled(!model.mayAdd)
                if !model.mayAdd {
                    Button("Turn on try-on", action: model.askAgain)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                if model.isReplacing {
                    Button("Keep the photo I have", action: model.cancel)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                } else if model.canDelete {
                    // Something of a photo is left that can't be shown, after a delete that stopped half-way.
                    deleteButton
                }
            case .checking:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Checking your photo")
                        .foregroundStyle(Theme.inkMuted)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .accessibilityElement(children: .combine)
            case let .retake(reason):
                BodyPhotoNote(symbol: "exclamationmark.triangle", text: reason)
                Button("Try another photo", action: model.chooseAnother)
                    .buttonStyle(.pill(.primary))
                    .frame(maxWidth: .infinity)
            case let .candidate(prepared, warnings):
                BodyPhotoPicture(jpeg: prepared.jpeg)
                ForEach(warnings, id: \.self) { warning in
                    BodyPhotoNote(symbol: "exclamationmark.triangle", text: warning.message)
                }
                Button("Use this photo", action: model.use)
                    .buttonStyle(.pill(.primary))
                    .frame(maxWidth: .infinity)
                Button("Try another photo", action: model.chooseAnother)
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            case let .kept(jpeg, warnings):
                BodyPhotoPicture(jpeg: jpeg)
                // What the check said when the photo was kept, every time it's looked at: the try-ons drawn from
                // it come out accordingly.
                ForEach(warnings, id: \.self) { warning in
                    BodyPhotoWarningLine(warning: warning)
                }
                Text("Kept on your iPhone. It's sent only when you ask to see an outfit on you.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                Button("Replace photo", action: model.chooseAnother)
                    .buttonStyle(.pill(.primary))
                    .frame(maxWidth: .infinity)
                deleteButton
            }
            if let failure = model.failure {
                BodyPhotoNote(symbol: "exclamationmark.triangle", text: failure)
            }
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $picked, matching: .images)
        .onChange(of: picked) {
            guard let item = picked else { return }
            picked = nil
            Task { await model.picked { try? await item.loadTransferable(type: Data.self) } }
        }
        // Try-on's own question, before a photo is added. It closes only by its two buttons.
        .sheet(isPresented: Binding(get: { model.isAskingPermission }, set: { _ in })) {
            TryOnConsentView(canAllow: model.canAllow, onAllow: model.allow, onDecline: model.decline)
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraPicker(
                // The camera's own JPEG keeps which way up it was held; the model's re-encode turns it upright.
                onPhoto: { shot in
                    let jpeg = shot.jpegData(compressionQuality: 0.95)
                    Task { await model.picked { jpeg } }
                },
                onFinish: { isTakingPhoto = false }
            )
            .ignoresSafeArea()
        }
    }

    private var sources: some View {
        VStack(spacing: 12) {
            if CameraPicker.isAvailable {
                Button("Take a photo") { isTakingPhoto = true }
                    .buttonStyle(.pill(.primary))
                Button("Choose from library") { isPickingPhoto = true }
                    .buttonStyle(.pill(.quiet))
            } else {
                Button("Choose from library") { isPickingPhoto = true }
                    .buttonStyle(.pill(.primary))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var deleteButton: some View {
        Button("Delete my photo", role: .destructive) { isConfirmingDelete = true }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .deletePhotoConfirmation(isPresented: $isConfirmingDelete, onDelete: model.delete)
    }
}

/// What makes a photo work, with examples of an invented person: no real person is shown.
private struct BodyPhotoTips: View {
    private static let tips = [
        "Head to feet",
        "Facing the camera",
        "Only you",
        "Plain clothes",
        "Nothing in your hands",
        "A plain wall behind you",
        "Even light",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("One photo of you, used for every try-on. The better it is, the better the pictures.")
                .foregroundStyle(Theme.ink)
            BodyPhotoExamples()
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Self.tips, id: \.self) { tip in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.terracotta)
                            .accessibilityHidden(true)
                        Text(tip)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                    }
                }
            }
        }
    }
}

private struct BodyPhotoPicture: View {
    let jpeg: Data

    var body: some View {
        if let image = UIImage(data: jpeg) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: Theme.cardRadius))
                .frame(maxWidth: .infinity, maxHeight: 420)
                .accessibilityLabel("Your photo")
        }
    }
}

/// A warning that stays with the kept photo: what's wrong, and what to do about it.
private struct BodyPhotoWarningLine: View {
    let warning: BodyPhotoWarning

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Theme.terracotta)
                .accessibilityHidden(true)
            Text([warning.message, warning.fix].compactMap(\.self).joined(separator: " "))
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A reason or a warning about a photo: an icon as well as words, never color alone.
private struct BodyPhotoNote: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Theme.terracotta)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.butter, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Asks before the photo of the user is deleted. Attached to the button that opens it: a confirmation is
    /// anchored to the view it's on.
    func deletePhotoConfirmation(isPresented: Binding<Bool>, onDelete: @escaping () -> Void) -> some View {
        confirmationDialog("Delete your photo?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete my photo", role: .destructive, action: onDelete)
        } message: {
            Text("Try-on pictures made from it go too.")
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        BodyPhotoView()
    }
    .environment(\.dependencies, .preview())
    .environment(AIConsentModel(store: PreviewConsent()))
}
#endif
