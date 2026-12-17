/// How a try-on's picture is shown on the outfit screen. Two looks built to be chosen between from screenshots; the
/// app shows `a` unless the screenshot stage is launched with the other. When one is chosen, the other's view goes
/// (`TryOnInPage` or `TryOnOnMe`) and this with it.
enum TryOnStyle: String, Sendable {
    /// The picture in the page, above the pieces, with the month's count as a badge on it.
    case a
    /// "Outfit | On me" where the collage is, and the count on the pinned button.
    case b
}
