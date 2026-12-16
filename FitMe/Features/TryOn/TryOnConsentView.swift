import SwiftUI

/// Try-on's own question, asked before any photo of the user is sent: what goes to whom, and for how long. Nothing
/// else turns try-on on (see `AIConsentModel`).
struct TryOnConsentView: View {
    /// Whether Claude is on. Off, Allow is disabled: Claude checks every picture, and this screen turns on neither.
    let canAllow: Bool
    let onAllow: () -> Void
    let onDecline: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "figure.stand")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.terracotta)
                    .accessibilityHidden(true)
                Text("See outfits on you")
                    .font(Theme.title(32))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "Take one photo of yourself and FitMe can show you wearing any outfit. Use a photo of you only. "
                        + "You must be 18 or older."
                )
                .foregroundStyle(Theme.ink)
                ConsentPoint(
                    symbol: "person.crop.rectangle",
                    title: "Your photo",
                    detail: "Kept on your iPhone until you delete it. FitMe's server never keeps it."
                )
                ConsentPoint(
                    symbol: "wand.and.stars",
                    title: "Who sees it",
                    detail: "For each try-on, your photo, face and body included, and photos of the outfit's pieces "
                        + "go through FitMe's server to Gemini, Google's AI, which draws the picture, and to Claude, "
                        + "Anthropic's AI, which checks it."
                )
                ConsentPoint(
                    symbol: "clock.arrow.circlepath",
                    title: "How long they keep it",
                    detail: "Google keeps requests and pictures up to 55 days to detect abuse; its staff may review "
                        + "flagged ones, and it trains nothing on them but its abuse checks. Anthropic keeps them up "
                        + "to 30 days, longer only if they're flagged for misuse, and doesn't train its AI on them. "
                        + "If your iPhone doesn't confirm a picture arrived, FitMe's server holds it up to 24 hours "
                        + "so it isn't made twice."
                )
                Text("You can turn try-on off or delete your photo in Settings, under AI and privacy.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                Link("Read the privacy policy", destination: PrivacyLinks.policy)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 32)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if !canAllow {
                    Text("Try-on needs Use AI on: Claude checks every picture.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                        .multilineTextAlignment(.center)
                }
                Button("Allow try-on", action: onAllow)
                    .buttonStyle(.pill(.primary))
                    .frame(maxWidth: .infinity)
                    .disabled(!canAllow)
                Button("Not now", action: onDecline)
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 4)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 12)
            .background(Theme.canvas)
        }
        .background(Theme.canvas)
        .tint(Theme.terracotta)
        .interactiveDismissDisabled()
    }
}

#if DEBUG
#Preview("Claude on") {
    TryOnConsentView(canAllow: true) {} onDecline: {}
}

#Preview("Claude off") {
    TryOnConsentView(canAllow: false) {} onDecline: {}
}
#endif
