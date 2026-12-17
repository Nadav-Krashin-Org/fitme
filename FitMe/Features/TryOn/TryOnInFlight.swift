import Observation

/// The outfits a try-on is on its way for, for the whole app. A try-on goes on after its screen closes, so the
/// outfit opened again (or open twice at once) shows the wait instead of a button that would send a second one: one
/// try-on per outfit, from the tap until it ends.
@MainActor
@Observable
final class TryOnInFlight {
    private var outfits: Set<String> = []

    /// Made where the app's services are, off the main actor; there's nothing in it yet to guard.
    nonisolated init() {}

    func isReserved(_ outfit: String) -> Bool {
        outfits.contains(outfit)
    }

    /// Takes the outfit for one try-on. False, and nothing taken, when another try-on of it is on its way.
    func reserve(_ outfit: String) -> Bool {
        outfits.insert(outfit).inserted
    }

    /// The try-on that reserved the outfit ended: its picture or its failure is there to read.
    func release(_ outfit: String) {
        outfits.remove(outfit)
    }
}
