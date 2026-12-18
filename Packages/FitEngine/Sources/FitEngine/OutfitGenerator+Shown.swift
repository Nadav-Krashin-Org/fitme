import Foundation

/// Today's search: the outfits shown for a day, and the closest the closet has when nothing passes every rule.
extension OutfitGenerator {
    /// `strictSuggestions`; with `asked`, the closest outfits to its occasion, found as `context`'s and shown
    /// closest first (`chosen`). Beside the usual search runs one steered by how close the outfits come
    /// (`Closeness`), and the two are merged: nothing the usual search finds is lost, so the occasion a stand-in is
    /// found as can't change for the worse. That isn't a promise of the closest outfit in a closet too big to try in
    /// full. With nothing warm enough, the warmest are found as before, and closeness orders only among them.
    func shownOutfits(
        from closet: [Item],
        context: OutfitContext,
        limit: Int,
        mustInclude: Item?,
        closestTo asked: OutfitContext?
    ) -> [ScoredOutfit] {
        let extra = mustInclude.flatMap { $0.category.isExtra ? $0 : nil }
        // Stated taste steers the search, so outfits in loved colors are found in a closet too big to try in full.
        // When that shows too few, the search made without it fills in: taste never costs the day an outfit.
        // Too few is counted in the list chosen, not in what was found: five found can be four shown, when two
        // of them can't be shown side by side (`cannotBeShown`). The list is then chosen again from both.
        let pick = { (leniency: Leniency) -> (candidates: [ScoredOutfit], shown: [ScoredOutfit]) in
            let found = { (tasteGuidesSearch: Bool) in
                Self.withJacketsWorn(candidates(
                    from: closet,
                    context: context,
                    mustInclude: mustInclude,
                    closestTo: asked,
                    accepting: leniency,
                    tasteGuidesSearch: tasteGuidesSearch
                ), context: context)
            }
            var candidates = found(true)
            var shown = Self.chosen(candidates, limit: limit, closestTo: asked, scorer: scorer)
            if context.profile?.preferences.isEmpty == false, shown.count < limit {
                let known = Set(candidates.map(\.id))
                candidates = (candidates + found(false).filter { !known.contains($0.id) })
                    .sorted(by: Self.ranking(on: context.date))
                shown = Self.chosen(candidates, limit: limit, closestTo: asked, scorer: scorer)
            }
            return (candidates, shown)
        }
        var (candidates, shown) = pick(.none)
        // A warm coat asked for on a day it is a little warm for: with the piece it needs under it, it is warmer
        // than the day allows. That is closer to what was asked for than the coat straight over a tee.
        if candidates.isEmpty, let coat = mustInclude, coat.category == .outerwear, coat.warmth >= Rules.warmCoatFrom {
            (candidates, shown) = pick(.warmUnderCoat)
        }
        // Nothing passes every rule only because each warm coat would sit on a piece too light for it: a closet of
        // tees and a puffer on a cold day. The closest it has is shown, warm enough, rather than nothing.
        if candidates.isEmpty {
            (candidates, shown) = pick(.lightUnderCoat)
        }
        // Outfits too cold only with the piece asked for must not say the closet lacks a coat. Looked up only when
        // the search around the piece came back empty.
        let coldCause = { () -> ColdCause in
            guard mustInclude != nil else { return .closet }
            return dressesTheDay(from: closet, context: context, closestTo: asked) ? .pieceAskedFor : .closet
        }
        // With nothing warm enough, the warmest come first whatever was stated: taste is set aside for the day, so
        // it can't pick a colder outfit for its color, and so are the layer points, for its cut.
        if candidates.isEmpty {
            let tooCold = self.candidates(
                from: closet,
                context: context.withoutStatedTaste,
                mustInclude: mustInclude,
                closestTo: nil,
                accepting: .cold,
                tasteGuidesSearch: false
            )
            shown = tooCold.isEmpty ? [] : Self.chosen(
                Self.warmest(of: tooCold, because: coldCause()),
                limit: limit,
                closestTo: asked?.withoutStatedTaste,
                scorer: withoutLayerPoints.scorer
            )
        }
        return shown
            .map { $0.wearing(Finishing.finish($0.outfit, from: closet, context: context, including: extra)) }
    }

    /// Whether Today's search finds an outfit `leniency` accepts, searched as `shownOutfits` searches for it: what
    /// the replay checks an outfit it was offered against, since each pass is tried only when the ones before it
    /// found nothing.
    func findsOutfits(
        from closet: [Item],
        context: OutfitContext,
        mustInclude: Item?,
        closestTo asked: OutfitContext?,
        accepting leniency: Leniency
    ) -> Bool {
        let guidedOnly = context.profile?.preferences.isEmpty != false
        return (guidedOnly ? [true] : [true, false]).contains { guided in
            !candidates(
                from: closet,
                context: context,
                mustInclude: mustInclude,
                closestTo: asked,
                accepting: leniency,
                tasteGuidesSearch: guided
            )
            .isEmpty
        }
    }

    /// The outfits one of Today's searches finds: wearing the extra asked for, if one is, and with `asked`, those of
    /// the search steered to its occasion too (`Closeness`), after the usual ones. Nothing the usual search finds is
    /// lost, so the occasion a stand-in is found as can't change for the worse. That isn't a promise of the closest
    /// outfit in a closet too big to try in full.
    private func candidates(
        from closet: [Item],
        context: OutfitContext,
        mustInclude: Item?,
        closestTo asked: OutfitContext?,
        accepting leniency: Leniency,
        tasteGuidesSearch: Bool = true
    ) -> [ScoredOutfit] {
        let extra = mustInclude.flatMap { $0.category.isExtra ? $0 : nil }
        let clothing = extra == nil ? mustInclude : nil
        let wears = { (outfit: Outfit) in extra.map { Finishing.suits($0, outfit, context: context) } ?? true }
        // Partial outfits the extra can never suit are dropped before the beam is cut, so they don't crowd out the
        // ones it can.
        let mayWear = { (partial: Outfit) in
            extra.map { Finishing.mayStillSuit($0, partial, context: context) } ?? true
        }
        let search = { (toward: OutfitContext?) in
            (leniency == .cold ? withoutLayerPoints : self).build(
                from: closet,
                context: context,
                mustInclude: clothing,
                beam: beamWidth,
                accepting: leniency,
                tasteGuidesSearch: tasteGuidesSearch,
                isAskedFor: true,
                closeTo: toward,
                keeping: mayWear
            )
            .filter { wears($0.outfit) }
            .filter { leniency != .warmUnderCoat || Rules.isWarmCoatWithWhatItNeeds($0.outfit, context: context) }
        }
        let usual = search(nil)
        guard let asked else { return usual }
        let known = Set(usual.map(\.id))
        return usual + search(asked).filter { !known.contains($0.id) }
    }

    /// Whether the closet has outfits warm enough for the day without a piece asked for, searched as Today is
    /// without a piece: guided by stated taste first, so "the closet has warmer" is said of outfits Today would
    /// show. For the closest outfits to `asked`, the search steered to it is tried too, as it is for the outfits
    /// shown: the closet isn't blamed for warmth only that search finds. An outfit warm enough with a light piece
    /// under a warm coat counts: Today would show it.
    private func dressesTheDay(from closet: [Item], context: OutfitContext, closestTo asked: OutfitContext?) -> Bool {
        let steers: [OutfitContext?] = asked == nil ? [nil] : [nil, asked]
        return [true, false].contains { guided in
            steers.contains { toward in
                !build(
                    from: closet,
                    context: context,
                    mustInclude: nil,
                    beam: beamWidth,
                    accepting: .lightUnderCoat,
                    tasteGuidesSearch: guided,
                    closeTo: toward
                )
                .isEmpty
            }
        }
    }

    /// When nothing in the pool passes every rule, the closest it has, as Today shows them: first the outfits whose
    /// only fault is a piece too light for its warm coat, which are warm enough; with none, the warmest outfits
    /// that are right in every other way, marked `isWarmEnough == false` so the app can say a coat is missing.
    /// While packing, only for days nothing in the closet dresses, or a bag would stop growing before it has
    /// something warm. `usable` filters before they are chosen, so a warmer outfit that can't be used doesn't hide
    /// the ones that can. Stated taste and the layer points are set aside, as on Today's cold days: they must not put
    /// a colder outfit first for its color or its cut. `keepingTheWarmestFew` keeps every too-cold outfit within a
    /// step of the warmest, the warmest first, for days that each need their own top (packing). An outfit warm
    /// enough must still score `minScore`, as the
    /// packer's are (scored as usual): with none that does, nothing, since the closet then lacks a good outfit, not
    /// warmth.
    func warmestFallback(
        from pool: [Item],
        context: OutfitContext,
        mustInclude: Item?,
        beam: Int?,
        minScore: Double = 0,
        keepingTheWarmestFew: Bool = false,
        where usable: (Outfit) -> Bool = { _ in true }
    ) -> [ScoredOutfit] {
        func found(_ leniency: Leniency) -> [ScoredOutfit] {
            withoutLayerPoints.build(
                from: pool,
                context: context.withoutStatedTaste,
                mustInclude: mustInclude,
                beam: beam,
                accepting: leniency
            )
            .filter { usable($0.outfit) }
        }
        let closest = found(.lightUnderCoat)
        guard closest.isEmpty else {
            return closest.filter { ScoredOutfit(
                outfit: $0.outfit,
                breakdown: scorer.score($0.outfit, context: context)
            )
            .score >= minScore
            }
        }
        return Self.warmest(of: found(.cold), because: .closet, pairingSettlesTies: !keepingTheWarmestFew)
    }

    /// The outfits without the ones that wear a mid layer alone short of the day's warmth when the same clothes with a
    /// jacket over them were found: within a step of the day, a fleece alone is allowed, and with a jacket that goes
    /// over it, it is what is worn.
    static func withJacketsWorn(_ found: [ScoredOutfit], context: OutfitContext) -> [ScoredOutfit] {
        let floor = Weather.warmthTarget(at: context.dressingWeather.coolestC).lowerBound
        let covered = Set(found.compactMap { scored -> String? in
            guard scored.outfit.midLayer != nil, scored.outfit.outerwear != nil else { return nil }
            return Outfit(items: scored.outfit.items.filter { $0.category != .outerwear }).id
        })
        return found.filter { scored in
            let outfit = scored.outfit
            return outfit.midLayer == nil || outfit.outerwear != nil || Rules.upperWarmth(of: outfit) >= floor
                || !covered.contains(Outfit(items: outfit.items).id)
        }
    }

    /// The warmest of outfits that are all too cold for the day, marked as not warm enough: those within a step of
    /// the warmest. Warmth comes first; keeping the pairing rule only settles a tie: one with a piece too light for
    /// its warm coat goes only when nothing that pairs well is as warm. Without `pairingSettlesTies`, all of them,
    /// the warmest first.
    private static func warmest(
        of tooCold: [ScoredOutfit],
        because cause: ColdCause,
        pairingSettlesTies: Bool = true
    ) -> [ScoredOutfit] {
        let warmth = { (scored: ScoredOutfit) in Rules.upperWarmth(of: scored.outfit) }
        guard let warmest = tooCold.map(warmth).max() else { return [] }
        let warmestFew = tooCold.filter { warmth($0) >= warmest - 1 }
        guard pairingSettlesTies else {
            return warmestFew.enumerated()
                .sorted { a, b in (warmth(b.element), a.offset) < (warmth(a.element), b.offset) }
                .map { ScoredOutfit(outfit: $0.element.outfit, breakdown: $0.element.breakdown, coldCause: cause) }
        }
        let warmestPairingWell = warmestFew.filter { !Rules.isTooLightUnderCoat($0.outfit) }.map(warmth).max()
        return warmestFew
            .filter { !Rules.isTooLightUnderCoat($0.outfit) || warmth($0) > warmestPairingWell ?? .min }
            .map { ScoredOutfit(outfit: $0.outfit, breakdown: $0.breakdown, coldCause: cause) }
    }
}

extension OutfitGenerator {
    /// The rules a search may let an outfit break, when the search that keeps every rule found nothing.
    enum Leniency {
        /// Every rule kept.
        case none
        /// A piece too light for the warm coat over it (`Rules.isTooLightUnderCoat`), and nothing else.
        case lightUnderCoat
        /// A little warm for the day, with a layer it wouldn't need for warmth: a warm coat asked for, over the piece
        /// it needs under it (`Rules.isWarmCoatWithWhatItNeeds` says which outfits).
        case warmUnderCoat
        /// Too cold for the day, and maybe a piece too light for the warm coat: both are the closet's lack.
        case cold

        func accepts(_ violations: [Violation]) -> Bool {
            switch self {
            case .none: violations.isEmpty
            case .lightUnderCoat: violations.allSatisfy { $0 == .tooLightUnderCoat }
            case .warmUnderCoat: violations.allSatisfy { $0 == .tooWarm || $0 == .unneededLayer }
            case .cold: violations.contains(.tooCold)
                && violations.allSatisfy { $0 == .tooCold || $0 == .tooLightUnderCoat }
            }
        }
    }
}
