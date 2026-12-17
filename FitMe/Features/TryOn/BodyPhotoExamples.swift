import SwiftUI

/// A photo that won't work for try-on, shown on the photo screen so the mistake is seen before it's made. The people
/// in the examples are invented: the pictures were drawn for the app, and no one real is in them.
enum BodyPhotoMistake: CaseIterable {
    case feetCutOff, mirrorSelfie, someoneElse, backTurned, bagOrBusy

    var label: String {
        switch self {
        case .feetCutOff: "Feet cut off"
        case .mirrorSelfie: "Mirror selfie"
        case .someoneElse: "Someone else in it"
        case .backTurned: "Back to the camera"
        case .bagOrBusy: "Coat, bag or busy background"
        }
    }

    /// What the check on the phone says of a photo like this, in the check's own words, so the example and the
    /// check never say two things. Nil where the check has nothing to tell it by: a mirror, a coat, a busy room.
    var checkSays: String? {
        switch self {
        case .feetCutOff: BodyPhotoWarning.feetCutOff.message
        case .someoneElse: BodyPhotoProblem.severalPeople.message
        case .backTurned: BodyPhotoProblem.noFace.message
        case .mirrorSelfie, .bagOrBusy: nil
        }
    }

    /// The picture's name in the asset catalog.
    var picture: String {
        switch self {
        case .feetCutOff: "BodyExampleFeetCutOff"
        case .mirrorSelfie: "BodyExampleMirrorSelfie"
        case .someoneElse: "BodyExampleSomeoneElse"
        case .backTurned: "BodyExampleBackTurned"
        case .bagOrBusy: "BodyExampleBagBusy"
        }
    }

    static let goodPicture = "BodyExampleGood"
}

/// The good example, and under it the mistakes in a row to scroll through.
struct BodyPhotoExamples: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                BodyPhotoExamplePicture(name: BodyPhotoMistake.goodPicture, width: 150)
                Label("Like this", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.sageInk)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Like this: you alone, head to feet, facing the camera, in front of a plain wall")
            ScrollView(.horizontal, showsIndicators: false) {
                // Five short cards: a plain stack, laid out at once.
                HStack(alignment: .top, spacing: 12) {
                    ForEach(BodyPhotoMistake.allCases, id: \.self) { mistake in
                        BodyPhotoMistakeCard(mistake: mistake)
                    }
                }
            }
        }
    }
}

private struct BodyPhotoMistakeCard: View {
    let mistake: BodyPhotoMistake

    private static let width: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BodyPhotoExamplePicture(name: mistake.picture, width: Self.width)
            // A cross as well as the color: not like this.
            Label(mistake.label, systemImage: "xmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.terracotta)
            if let says = mistake.checkSays {
                Text(says)
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.width, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ["Not like this: \(mistake.label)", mistake.checkSays].compactMap(\.self)
                .joined(separator: ". ")
        )
    }
}

/// One example, at the photos' own 3:4.
private struct BodyPhotoExamplePicture: View {
    let name: String
    let width: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .scaledToFill()
            .frame(width: width, height: width * 4 / 3)
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
            .accessibilityHidden(true)
    }
}
