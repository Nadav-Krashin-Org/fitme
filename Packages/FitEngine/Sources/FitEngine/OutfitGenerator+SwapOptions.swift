import Foundation

public extension OutfitGenerator {
    /// Every version of the outfit with `piece` of its clothes swapped for another of its kind in the closet, or
    /// gone for a layer or either of two tops: each offered, or left out with the first reason that applies
    /// (`SwapReason`). One look at each version decides which, so the two lists can't disagree. What `swaps` offers.
    ///
    /// A version is judged as it would be worn: its extras refitted (`Finishing.refit`), and the pieces it keeps as
    /// the closet has them now, so one sent to the laundry since the outfit was shown counts (one filed under another
    /// category since stays as it was, in its place). One that would lose
    /// the piece asked for (`builtAround`) isn't listed at all; that piece is judged as asked for. `rejected` are the
    /// outfits turned down with ✕, as they are now. `shown` are the other outfits on the screen the version would
    /// take its place on. `standIn` as for `swaps`.
    ///
    /// An extra's versions are judged by `extraOptions`.
    func swapOptions(
        replacing piece: Item,
        in outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        rejected: Set<String>,
        builtAround asked: Item? = nil,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil,
        beside shown: [Outfit] = [],
        forcedIn forced: Set<String> = []
    ) -> SwapOptions {
        guard !piece.category.isExtra else {
            return extraOptions(
                replacing: piece,
                in: outfit,
                from: closet,
                context: context,
                builtAround: asked,
                coldCause: coldCause,
                standIn: standIn,
                beside: shown,
                forcedIn: forced
            )
        }
        let byID = Dictionary(closet.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // A piece filed under another category since keeps its place as it was, as the outfit's detail keeps it.
        let live = { (item: Item) in byID[item.id].flatMap { $0.category == item.category ? $0 : nil } ?? item }
        let worn = Outfit(items: outfit.allItems.map(live))
        let piece = live(piece)
        // The replacement takes the piece's place, so of two tops the other stays over or under it.
        let replacements: [Item?] = closet.filter { other in
            other.category == piece.category && !worn.items.contains { $0.id == other.id }
        }
        // Either of two tops can come off, leaving the other alone.
        let isLayer = [ItemCategory.midLayer, .outerwear].contains(piece.category)
            || (worn.innerTop != nil && piece.category == .top)
        let judged = SwapJudgment(context: context, rejected: rejected, asked: asked, shown: shown)
        var offered: [ScoredOutfit] = []
        var leftOut: [LeftOut] = []
        for replacement in replacements + (isLayer ? [nil] : []) {
            let clothes = Outfit(items: worn.clothes(replacing: piece, with: replacement))
            let version = ScoredOutfit(
                outfit: clothes,
                breakdown: scorer.score(clothes, context: context),
                coldCause: nil,
                standIn: standIn
            )
            .wearing(Finishing.refit(worn, onto: clothes.items, from: closet, context: context))
            guard keeps(asked, version) else { continue }
            if let reason = judged.reason(for: version.outfit, bringingIn: replacement) {
                leftOut.append(LeftOut(version: version, reason: reason))
            } else {
                offered.append(version)
            }
        }
        let ranking = Self.ranking(on: context.date)
        return SwapOptions(
            offered: offered.sorted(by: ranking),
            leftOut: leftOut.sorted { a, b in
                a.reason.group != b.reason.group ? a.reason.group < b.reason.group : ranking(a.version, b.version)
            }
        )
    }
}

/// What keeps a version of an outfit from being offered as a swap (`OutfitGenerator.swapOptions`).
struct SwapJudgment {
    let context: OutfitContext
    let rejected: Set<String>
    let asked: Item?
    let shown: [Outfit]

    /// The first reason that applies, a group at a time; nil when it can be offered. `outfit` is the version as it
    /// would be worn; `replacement` the piece it brings in, judged before the ones it keeps.
    func reason(for outfit: Outfit, bringingIn replacement: Item?) -> SwapReason? {
        if let onScreen = onScreen(outfit) {
            // What stops it from being swapped in, whatever else is wrong with it.
            return onScreen
        }
        if outfit.allItems.contains(where: { !$0.isAvailable }) {
            return .inTheLaundry
        }
        if rejected.contains(outfit.id) {
            return .turnedDown
        }
        // The piece asked for is worn as asked, whatever the day says about it.
        let pieces = [replacement].compactMap(\.self) + outfit.items.filter { $0 != replacement && $0 != asked }
        if let ineligible = pieces.lazy.compactMap({ Rules.ineligibility(of: $0, for: context) }).first {
            return ineligible
        }
        return Rules.problems(of: Outfit(items: outfit.items), context: context, builtAround: asked).first
            .map(SwapReason.outfit)
    }

    /// Whether it would put an outfit on screen twice or beside one it can't be shown with, looked for across the
    /// whole screen: the same outfit, then the same two tops the other way round, then a second tee over a long
    /// sleeve.
    private func onScreen(_ outfit: Outfit) -> SwapReason? {
        Self.onScreen(outfit, beside: shown)
    }

    /// What keeps every version of an extra off the list, the clothes staying as they are: they would be on screen
    /// (`onScreen`), or they are a short sleeve over a short sleeve, as an outfit saved before that rule can be, or a
    /// piece too light for the warm coat over it (`Rules.isTooLightUnderCoat`) only since a piece was edited.
    /// `outfit` is the clothes as the closet has them now; `asShown` as the card shows them. A card shown with a
    /// light piece under its coat was let through on purpose, the closest the closet had or swapped in anyway, and
    /// its extras can still change.
    static func clothesBlock(_ outfit: Outfit, beside shown: [Outfit], asShown: Outfit? = nil) -> SwapReason? {
        onScreen(outfit, beside: shown)
            ?? (Layering.wearsShortOverShort(outfit) ? .outfit(.shortSleeveOverShortSleeve) : nil)
            ?? lightUnderCoat(outfit, asShown: asShown ?? outfit)
    }

    /// `outfit`'s piece too light for its warm coat, when `asShown` wasn't shown with one.
    private static func lightUnderCoat(_ outfit: Outfit, asShown: Outfit) -> SwapReason? {
        guard let coat = outfit.outerwear, Rules.isTooLightUnderCoat(outfit), !Rules.isTooLightUnderCoat(asShown)
        else { return nil }
        return .outfit(.tooLightUnderCoat(coatWarmth: coat.warmth))
    }

    /// `onScreen` beside `shown`: for an extra's versions too, which can only be on screen as their card's clothes.
    static func onScreen(_ outfit: Outfit, beside shown: [Outfit]) -> SwapReason? {
        if shown.contains(where: { $0.id == outfit.id }) {
            return .repeatsACard
        }
        if shown.contains(where: { OutfitGenerator.cannotBeShown(outfit, beside: $0, countingTheAllowance: false) }) {
            return .sameTopsOtherWayRound
        }
        if shown.contains(where: { OutfitGenerator.cannotBeShown(outfit, beside: $0) }) {
            return .secondTeeOverLongSleeve
        }
        return nil
    }
}
