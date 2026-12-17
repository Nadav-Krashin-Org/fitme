import SwiftUI

/// Look B, "outfit or on me": once there's a try-on (its wait, or its picture) a two-way switch appears where the
/// collage is, and "On me" shows the picture in the collage's place, at its size. One of two looks being chosen
/// between (`TryOnStyle`).
struct TryOnOnMe<Collage: View>: View {
    let model: TryOnModel
    /// The width the page's content has.
    let width: CGFloat
    /// The collage's height: the picture takes the same.
    let height: CGFloat
    @ViewBuilder let collage: Collage
    @State private var isOnMe = false

    /// Whether there's anything to show under "On me": a try-on on its way, or a picture.
    static func offers(_ state: TryOnModel.State) -> Bool {
        switch state {
        case .waiting, .picture: true
        case .offer, .failed: false
        }
    }

    /// Which side a change of the try-on turns the switch to, or nil to leave it where it is. A try-on just asked
    /// for, and its picture, are what the person wants to see; a failure has nothing to show there. A picture kept
    /// from before leaves the outfit up: the screen is opened to look at the outfit.
    static func turns(to state: TryOnModel.State) -> Bool? {
        switch state {
        case .waiting: true
        case .picture: nil
        case .offer, .failed: false
        }
    }

    var body: some View {
        let offers = Self.offers(model.state)
        VStack(spacing: 12) {
            if offers {
                Picker("What to show", selection: $isOnMe) {
                    Text("Outfit").tag(false)
                    Text("On me").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if offers, isOnMe {
                onMe
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
            } else {
                collage
            }
        }
        .onChange(of: model.state) { _, state in
            isOnMe = Self.turns(to: state) ?? isOnMe
        }
    }

    @ViewBuilder private var onMe: some View {
        switch model.state {
        case let .picture(picture, _):
            TryOnPictureView(picture: picture, room: CGSize(width: width, height: height))
        case .waiting:
            TryOnWait()
        case .offer, .failed:
            EmptyView()
        }
    }
}
