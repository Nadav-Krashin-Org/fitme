import SwiftUI

/// "See it on me", pinned at the bottom of the outfit screen so it's there however far the pieces are scrolled.
struct TryOnBar: View {
    let model: TryOnModel
    let style: TryOnStyle

    static let feetNote = "Your feet are cut off in your photo, so the shoes will be guessed."

    /// What the button says, or nil when there is none: during the wait, and after a failure that trying again
    /// wouldn't change.
    static func title(for state: TryOnModel.State, style: TryOnStyle) -> String? {
        switch state {
        case .offer:
            "See it on me"
        case .waiting:
            nil
        case let .picture(_, remaining):
            // "On me" has the picture where the collage is, at its size: no room on it for the count.
            if style == .b, let remaining {
                "Try again · \(remaining) left"
            } else {
                "Try again"
            }
        case let .failed(failure):
            failure.canTryAgain ? "Try again" : nil
        }
    }

    /// The line over the button: whenever there is a button, since every one of them sends a try-on, and the shoes
    /// will be guessed (`TryOnModel.guessesShoes`).
    static func note(for state: TryOnModel.State, style: TryOnStyle, guessesShoes: Bool) -> String? {
        guessesShoes && title(for: state, style: style) != nil ? feetNote : nil
    }

    var body: some View {
        if let title = Self.title(for: model.state, style: style) {
            VStack(spacing: 8) {
                if let note = Self.note(for: model.state, style: style, guessesShoes: model.guessesShoes) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { model.run { await $0.seeItOnMe() } } label: {
                    Text(title)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill(.accent))
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Theme.canvas)
            // A hairline, so the pieces scrolling under the bar end somewhere.
            .overlay(alignment: .top) {
                Theme.line.frame(height: 1)
            }
        }
    }
}

/// What the outfit screen does for try-on around its scrolling content: the pinned button, reading what's kept for
/// the outfit shown, and try-on's own question. On the screen and not on the section in the list, which shows
/// nothing at all while there's only the button.
struct TryOnHost: ViewModifier {
    /// Nil where try-on doesn't show: then this does nothing.
    let model: TryOnModel?
    /// The outfit shown now and its pieces' pictures.
    let inputs: TryOnInputs
    let style: TryOnStyle

    /// What the kept picture is read again for: the outfit or a piece's picture changed, or the model arrived.
    private struct Shown: Equatable {
        let inputs: TryOnInputs
        let hasModel: Bool
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let model {
                    TryOnBar(model: model, style: style)
                }
            }
            // Again every time the outfit, a piece's picture or the screen coming back into view may have changed
            // what there is to show; the model skips what hasn't changed.
            .task(id: Shown(inputs: inputs, hasModel: model != nil)) { await model?.show(inputs) }
            // Try-on's own question. It closes only by its two buttons.
            .sheet(isPresented: Binding(get: { model?.isAskingPermission ?? false }, set: { _ in })) {
                if let model {
                    TryOnConsentView(
                        canAllow: model.canAllow,
                        onAllow: { model.run { await $0.allow() } },
                        onDecline: model.decline
                    )
                }
            }
    }
}
