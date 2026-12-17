import SwiftUI

/// "See it on me", pinned at the bottom of the outfit screen so it's there however far the pieces are scrolled.
struct TryOnBar: View {
    let model: TryOnModel

    static let feetNote = "Your feet are cut off in your photo, so the shoes will be guessed."

    /// What the button says, or nil when there is none: during the wait, and after a failure that trying again
    /// wouldn't change.
    /// The bar is for the first try-on of an outfit alone. Once there's a wait, a picture or a failure it's gone:
    /// "Try again" is on the picture and in the failure's card, beside what it's about.
    static func showsButton(for state: TryOnModel.State) -> Bool {
        state == .offer
    }

    /// Whether a try-on can be sent from what's on screen: the bar's button, the picture's "Try again" or the
    /// failure card's.
    static func sends(_ state: TryOnModel.State) -> Bool {
        switch state {
        case .offer: true
        case .waiting: false
        case let .picture(_, remaining, _): TryOnModel.offersTryAgain(remaining: remaining)
        case let .failed(failure): failure.canTryAgain
        }
    }

    // The line about feet, wherever a try-on can be sent from and the shoes will be guessed
    // (`TryOnModel.guessesShoes`): over the bar's button, under the picture, in the failure's card.

    static func note(for state: TryOnModel.State, guessesShoes: Bool) -> String? {
        guessesShoes && sends(state) ? feetNote : nil
    }

    var body: some View {
        if Self.showsButton(for: model.state) {
            VStack(spacing: 8) {
                TryOnFeetNote(model: model)
                Button { model.run { await $0.seeItOnMe() } } label: {
                    Text("See it on me")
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

/// The line about feet cut off in the photo, when it applies to what's on screen (`TryOnBar.note`).
struct TryOnFeetNote: View {
    let model: TryOnModel

    var body: some View {
        if let note = TryOnBar.note(for: model.state, guessesShoes: model.guessesShoes) {
            Text(note)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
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

    /// What the kept picture is read again for: the outfit or a piece's picture changed, or the model arrived.
    private struct Shown: Equatable {
        let inputs: TryOnInputs
        let hasModel: Bool
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let model {
                    TryOnBar(model: model)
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
