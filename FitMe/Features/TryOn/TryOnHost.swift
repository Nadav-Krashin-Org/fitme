import SwiftUI

/// What the outfit screen does for try-on around its scrolling content: reading what's kept for the outfit shown,
/// and try-on's own question. On the screen and not on the section in the page, so a question asked while the
/// section is scrolled away still shows.
struct TryOnHost: ViewModifier {
    /// Nil where try-on doesn't show: then this does nothing.
    let model: TryOnModel?
    /// The outfit shown now and its pieces' pictures.
    let inputs: TryOnInputs

    /// What the kept picture is read again for: the outfit or a piece's picture changed, the model arrived, or
    /// another screen's try-on of the outfit started or ended.
    private struct Shown: Equatable {
        let inputs: TryOnInputs
        let hasModel: Bool
        let isOnItsWay: Bool
    }

    func body(content: Content) -> some View {
        content
            // Again every time the outfit, a piece's picture or the screen coming back into view may have changed
            // what there is to show; the model skips what hasn't changed. Only reads: a try-on starts from a tap.
            .task(id: Shown(
                inputs: inputs,
                hasModel: model != nil,
                isOnItsWay: model?.isOnItsWay(inputs) ?? false
            )) { await model?.show(inputs) }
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
