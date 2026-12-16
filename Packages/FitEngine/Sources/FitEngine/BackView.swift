import Foundation

/// An outfit as it's seen from behind. A plain tee with a large print across its shoulders counted as plain: with
/// striped trousers it was one pattern from the front and two to whoever walked behind.
///
/// A piece is seen from behind by its `backLook`, or by its front when it has none (the same on both sides). What
/// is over a piece hides its back: a jacket hides everything under it, a mid layer the top or the one-piece under
/// it, and a top worn under another top never shows its back at all, since the top over it stays on. Trousers and
/// shoes always show. A backpack hides nothing, and an extra's own back isn't considered.
///
/// Layers come off, indoors or as the day warms, whatever the dress code, so an outfit is several pictures: as
/// worn, with the jacket off, and with the jacket and the mid layer off. Each is judged apart, since a print under
/// a jacket and the jacket's own back are never seen at once.
enum BackView {
    /// The clothes seen from behind in each picture of the outfit, as worn first, each piece as it looks from
    /// there. Only the pictures the outfit has: with no layer, the one.
    ///
    /// Each piece keeps its front's colors, so two prints are still asked whether they share a color
    /// (`OutfitScorer.patternBalance`) by the colors of the fronts. That is an approximation: no colors are read
    /// from a back.
    static func views(of outfit: Outfit) -> [[Item]] {
        let alwaysSeen = outfit.items.filter { $0.category == .bottom || $0.category == .shoes }
        // Outermost first: each is seen once everything before it is off. The base is the top that's seen or the
        // one-piece, never the top under another.
        let upper = [outfit.outerwear, outfit.midLayer, outfit.top ?? outfit.onePiece].compactMap(\.self)
        guard !upper.isEmpty else { return [alwaysSeen.map(\.seenFromBehind)] }
        return upper.map { seen in ([seen] + alwaysSeen).map(\.seenFromBehind) }
    }

    /// Every picture of the outfit's clothes, the front first and then each from behind. From the front every
    /// piece counts, as it always has: an open jacket shows what is under it.
    ///
    /// With no back look on any piece the front is the only picture: every view from behind would hold some of
    /// the front's pieces as the front shows them, and couldn't look worse than it. So such an outfit is judged
    /// exactly as it was before backs counted, and costs a search of thousands of outfits nothing more.
    static func pictures(of outfit: Outfit) -> [[Item]] {
        outfit.items.contains { $0.backLook != nil } ? [outfit.items] + views(of: outfit) : [outfit.items]
    }
}

public extension ItemCategory {
    /// Whether a piece of this kind has a back that outfits count: the clothes and the shoes. An extra's back
    /// isn't considered, so a photo of one is only shown, never read (the app asks this before it sends one).
    var isSeenFromBehind: Bool {
        isCore
    }
}

extension Item {
    /// The piece as it looks from behind: with its back's pattern and statement when it has a `backLook` that
    /// counts, itself otherwise.
    var seenFromBehind: Item {
        guard category.isSeenFromBehind, let backLook else { return self }
        var seen = self
        seen.pattern = backLook.pattern
        seen.isStatement = backLook.isStatement
        return seen
    }
}

extension OutfitScorer {
    /// How the outfit's patterns and statement pieces score, in the one picture of it where they cost the total
    /// most (`BackView.pictures`): the front, or a view from behind. One picture decides both scores. The lowest of
    /// each across the pictures would count a print seen only with the jacket off against a loud jacket seen only
    /// with it on, and nobody sees both. The front decides a tie.
    func patternAndStatement(of outfit: Outfit) -> (pattern: Double, statement: Double) {
        let scores = BackView.pictures(of: outfit).map { picture in
            (pattern: Self.patternBalance(picture), statement: Self.statementBudget(picture))
        }
        let cost = { (score: (pattern: Double, statement: Double)) in
            weights.pattern * score.pattern + weights.statement * score.statement
        }
        // `min(by:)` keeps the first of equals: the front.
        return scores.min { cost($0) < cost($1) } ?? (1, 1)
    }
}
