import Foundation

public extension OutfitGenerator {
    /// "Add a …": the outfit (as the closet has its pieces now, `live`) with each extra of a kind it goes without,
    /// offered when it suits (`additions`, best fit first) or left out with the first of `Finishing`'s rules it fails
    /// (`Finishing.mismatch`). Nothing when it already wears one of that kind. `builtAround`, `coldCause`, `standIn`
    /// and `shown` as for `swapOptions`.
    func additionOptions(
        of category: ItemCategory,
        to outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        builtAround asked: Item? = nil,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil,
        beside shown: [Outfit] = [],
        forcedIn forced: Set<String> = []
    ) -> SwapOptions {
        guard !outfit.extras.contains(where: { $0.category == category }) else { return SwapOptions(offered: []) }
        let live = Self.live(outfit, in: closet, forcedIn: forced)
        let worn = scoredAsWorn(live, context: context, coldCause: coldCause, standIn: standIn)
        return judgedExtras(
            category,
            onto: worn,
            from: closet,
            context: context,
            builtAround: asked,
            beside: shown,
            asShown: outfit
        )
    }

    /// The versions of the outfit (its other pieces as the closet has them now, `live`) with another extra of
    /// `piece`'s kind in its place, best fit first, then without it: each offered or left out with its reason, as
    /// `additionOptions`. The worn one isn't listed. An extra changes only the extras: the clothes stay, with their
    /// score and why they are shown though too cold, if they are (`coldCause`), and with whether they were turned
    /// down, which the card already shows.
    internal func extraOptions(
        replacing piece: Item,
        in outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        builtAround asked: Item? = nil,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil,
        beside shown: [Outfit] = [],
        forcedIn forced: Set<String> = []
    ) -> SwapOptions {
        let asShown = Outfit(items: outfit.allItems.filter { $0 != piece })
        let rest = Self.live(asShown, in: closet, forcedIn: forced)
        let worn = scoredAsWorn(rest, context: context, coldCause: coldCause, standIn: standIn)
        let others = judgedExtras(
            piece.category,
            onto: worn,
            from: closet.filter { $0 != piece },
            context: context,
            builtAround: asked,
            beside: shown,
            asShown: asShown,
            skipping: piece.id
        )
        let without = keeps(asked, worn) ? [worn] : []
        if let blocked = SwapJudgment.clothesBlock(rest, beside: shown, asShown: asShown) {
            return SwapOptions(
                offered: others.offered,
                leftOut: others.leftOut + without.map { LeftOut(version: $0, bringingIn: nil, reason: blocked) }
            )
        }
        return SwapOptions(offered: others.offered + without, leftOut: others.leftOut)
    }

    /// `outfit` with each piece as the closet has it now, so an extra is judged against what is true (trousers
    /// re-tagged as joggers take no belt). A piece filed under another category since, or gone from the closet, keeps
    /// its place as it was, as a clothing swap and the outfit's detail keep it. An extra in the laundry now leaves, as
    /// the detail drops it, unless it was swapped in anyway (its id in `forced`, `ScoredOutfit.forcedExtras`): then
    /// it stays, and its card keeps saying why.
    internal static func live(_ outfit: Outfit, in closet: [Item], forcedIn forced: Set<String> = []) -> Outfit {
        let byID = Dictionary(closet.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let now = outfit.allItems.map { was in byID[was.id].flatMap { $0.category == was.category ? $0 : nil } ?? was }
        return Outfit(items: now.filter { !$0.category.isExtra || $0.isAvailable || forced.contains($0.id) })
    }

    /// `worn` with each extra of `category` in `closet` added: offered when it suits, best fit first
    /// (`Finishing.options`), else left out with why, by reason group. The extra with the id `skipping` is never left
    /// out: it is the one being swapped, which the closet may have edited since (and then offers, as before).
    /// `asShown` is the clothes as the card shows them (`SwapJudgment.clothesBlock`).
    private func judgedExtras(
        _ category: ItemCategory,
        onto worn: ScoredOutfit,
        from closet: [Item],
        context: OutfitContext,
        builtAround asked: Item? = nil,
        beside shown: [Outfit] = [],
        asShown: Outfit,
        skipping skipped: String? = nil
    ) -> SwapOptions {
        let outfit = worn.outfit
        let blocked = SwapJudgment.clothesBlock(outfit, beside: shown, asShown: asShown)
        let suiting = Finishing.options(category, for: outfit, from: closet, context: context)
        let versions = { (extra: Item) in worn.wearing(Outfit(items: outfit.allItems + [extra])) }
        var offered: [ScoredOutfit] = []
        var leftOut: [LeftOut] = []
        for extra in suiting {
            let version = versions(extra)
            guard keeps(asked, version) else { continue }
            if let blocked {
                leftOut.append(LeftOut(version: version, bringingIn: extra, reason: blocked))
            } else {
                offered.append(version)
            }
        }
        let listed = Set(suiting.map(\.id))
        for extra in closet where extra.category == category && !listed.contains(extra.id) && extra.id != skipped {
            let version = versions(extra)
            guard keeps(asked, version),
                  let reason = blocked ?? Finishing.mismatch(of: extra, with: outfit, context: context)
            else { continue }
            leftOut.append(LeftOut(version: version, bringingIn: extra, reason: reason))
        }
        return SwapOptions(
            offered: offered,
            leftOut: leftOut.enumerated()
                .sorted { a, b in
                    a.element.reason.group != b.element.reason.group
                        ? a.element.reason.group < b.element.reason.group : a.offset < b.offset
                }
                .map(\.element)
        )
    }
}
