import SwiftUI

/// What FitMe sends to which AI, shown before anything is sent. Continue turns it all on; the quiet way out keeps it
/// a choice, as App Review 5.1.2(i) asks of a third-party AI.
struct AIExplanationView: View {
    let kind: AIExplanation
    let onContinue: () -> Void
    /// "Continue without AI" on a first run, "Not now" after an update.
    let onDecline: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Image(systemName: "sparkles")
                    .font(.system(size: 34))
                    .foregroundStyle(Theme.terracotta)
                    .accessibilityHidden(true)
                Text("FitMe uses AI")
                    .font(Theme.title(32))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(lead)
                    .foregroundStyle(Theme.ink)
                ConsentPoint(
                    symbol: "tag",
                    title: "Fills in the details",
                    detail: "Photos of clothes you add or check before you buy, and the shop page you pick with Find "
                        + "online, go to Claude, Anthropic's AI, to name each piece and tag its colors, fit and "
                        + "fabric. A photo you add of a piece's back goes too, cut out, to read the back's pattern."
                )
                ConsentPoint(
                    symbol: "camera.aperture",
                    title: "Studio photos",
                    detail: "Each piece you add is drawn again as a clean photo on a plain background by Gemini, "
                        + "Google's AI. FitMe sends the piece, cut out or cropped close, with its name. Claude gets "
                        + "the same picture and the new one, to check it's the same piece. That includes photos "
                        + "already waiting to be reviewed."
                )
                ConsentPoint(
                    symbol: "bubble.left.and.text.bubble.right",
                    title: "The stylist",
                    detail: "For its picks and bag checks, Claude gets descriptions of your clothes, a back's "
                        + "pattern included, your taste, the occasion, the weather and the trip. In the chat it also "
                        + "gets what you write, the conversation so far, and photos you attach, which may show you."
                )
                Text(
                    "Your calendar's event titles never leave your iPhone, and the weather only uses your "
                        + "approximate location."
                )
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
                Text("Without AI you fill in the details yourself, and outfit suggestions still work.")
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
                Button("Continue", action: onContinue)
                    .buttonStyle(.pill(.primary))
                    .frame(maxWidth: .infinity)
                Button(declineTitle, action: onDecline)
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

    private var lead: String {
        switch kind {
        case .firstRun:
            "It does the tedious parts for you. Continue turns it on, and you can turn any part of it off in "
                + "Settings, under AI and privacy."
        case .update:
            "New in this version: studio photos and the stylist chat don't ask separately any more. Continue turns "
                + "on what you haven't answered yet; anything you turned off stays off. You can change it in Settings, "
                + "under AI and privacy."
        }
    }

    private var declineTitle: String {
        switch kind {
        case .firstRun: "Continue without AI"
        case .update: "Not now"
        }
    }
}

#if DEBUG
#Preview("First run") {
    AIExplanationView(kind: .firstRun) {} onDecline: {}
}

#Preview("Update") {
    AIExplanationView(kind: .update) {} onDecline: {}
}
#endif
