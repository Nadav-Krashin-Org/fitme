import SwiftUI

/// Under the picture a failed "Try again" began from (`TryOnModel.fallback`), why there's no new one: the failure's
/// words in a quiet line where the picture's notes were, and its way to Settings when it has one. "Try again" and
/// what's left of the month are on the picture's corners.
struct TryOnFailureLine: View {
    let failure: TryOnFailure
    /// Closes the outfit screen before going to Settings.
    let close: () -> Void

    /// What VoiceOver says of it, and says as it appears: the picture above it is the one there was.
    private var spoken: String {
        "\(failure.title). \(failure.line)"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // Decoration: the words say it all.
                Image(systemName: failure.symbol)
                    .foregroundStyle(Theme.terracotta)
                    .accessibilityHidden(true)
                Text(failure.line)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkMuted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            if failure.actions.contains(.openSettings) {
                TryOnSettingsButton(close: close)
            }
        }
        .onAppear { AccessibilityNotification.Announcement(spoken).post() }
    }
}

/// "Open Settings", in a failure's card or line: closes the outfit screen and opens the Settings tab. Its screens are
/// plain links with no path to set, so "AI and privacy" and "Your photo" are two taps from there; the failure's words
/// say where.
struct TryOnSettingsButton: View {
    let close: () -> Void
    /// Missing only in a preview without the tabs.
    @Environment(AppNavigation.self) private var navigation: AppNavigation?

    var body: some View {
        Button("Open Settings") {
            close()
            navigation?.tab = .settings
        }
        .buttonStyle(.pill(.quiet))
    }
}
