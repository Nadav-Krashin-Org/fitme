import Foundation

/// Builds outfits slot by slot (base → shoes → mid layer → outerwear), keeping the best partial outfits at each step.
public struct OutfitGenerator: Sendable {
    public var scorer: OutfitScorer
    /// How many partial outfits survive each step. Larger is slower but explores more.
    public var beamWidth: Int

    public init(scorer: OutfitScorer = OutfitScorer(), beamWidth: Int = 60) {
        self.scorer = scorer
        self.beamWidth = beamWidth
    }

    /// The best few outfits for the context's own occasion, picked to be different from each other, each finished
    /// with the extras that suit it. `mustInclude` can be a piece of clothing or an extra: with a bag, only outfits
    /// it suits are offered (chosen before the limit, so a bag that suits few outfits still gets them). Never a
    /// stand-in: `suggest` adds those when this finds nothing.
    public func strictSuggestions(
        from closet: [Item],
        context: OutfitContext,
        limit: Int = 5,
        mustInclude: Item? = nil
    ) -> [ScoredOutfit] {
        shownOutfits(from: closet, context: context, limit: limit, mustInclude: mustInclude, closestTo: nil)
    }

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
        let clothing = extra == nil ? mustInclude : nil
        let wears = { (outfit: Outfit) in extra.map { Finishing.suits($0, outfit, context: context) } ?? true }
        // Partial outfits the extra can never suit are dropped before the beam is cut, so they don't crowd out the
        // ones it can.
        let mayWear = { (partial: Outfit) in
            extra.map { Finishing.mayStillSuit($0, partial, context: context) } ?? true
        }
        let search = { (context: OutfitContext, acceptingCold: Bool, tasteGuidesSearch: Bool, toward: OutfitContext?) in
            (acceptingCold ? withoutLayerPoints : self).build(
                from: closet,
                context: context,
                mustInclude: clothing,
                beam: beamWidth,
                acceptingCold: acceptingCold,
                tasteGuidesSearch: tasteGuidesSearch,
                isAskedFor: true,
                closeTo: toward,
                keeping: mayWear
            )
            .filter { wears($0.outfit) }
        }
        let found = { (tasteGuidesSearch: Bool) -> [ScoredOutfit] in
            let usual = search(context, false, tasteGuidesSearch, nil)
            guard let asked else { return usual }
            let known = Set(usual.map(\.id))
            return usual + search(context, false, tasteGuidesSearch, asked).filter { !known.contains($0.id) }
        }
        // Stated taste steers the search, so outfits in loved colors are found in a closet too big to try in full.
        // When that shows too few, the search made without it fills in: taste never costs the day an outfit.
        // Too few is counted in the list chosen, not in what was found: five found can be four shown, when two
        // of them can't be shown side by side (`cannotBeShown`). The list is then chosen again from both.
        var candidates = found(true)
        var shown = Self.chosen(candidates, limit: limit, closestTo: asked, scorer: scorer)
        if context.profile?.preferences.isEmpty == false, shown.count < limit {
            let known = Set(candidates.map(\.id))
            candidates = (candidates + found(false).filter { !known.contains($0.id) })
                .sorted(by: Self.ranking(on: context.date))
            shown = Self.chosen(candidates, limit: limit, closestTo: asked, scorer: scorer)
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
            let tooCold = search(context.withoutStatedTaste, true, false, nil)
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

    /// Whether the closet has outfits warm enough for the day without a piece asked for, searched as Today is
    /// without a piece: guided by stated taste first, so "the closet has warmer" is said of outfits Today would
    /// show. For the closest outfits to `asked`, the search steered to it is tried too, as it is for the outfits
    /// shown: the closet isn't blamed for warmth only that search finds.
    private func dressesTheDay(from closet: [Item], context: OutfitContext, closestTo asked: OutfitContext?) -> Bool {
        let steers: [OutfitContext?] = asked == nil ? [nil] : [nil, asked]
        return [true, false].contains { guided in
            steers.contains { toward in
                !build(
                    from: closet,
                    context: context,
                    mustInclude: nil,
                    beam: beamWidth,
                    tasteGuidesSearch: guided,
                    closeTo: toward
                )
                .isEmpty
            }
        }
    }

    /// When nothing in the pool is warm enough for the day, the warmest outfits that are right in every other way,
    /// marked `isWarmEnough == false` so the app can say a coat is missing. While packing, only for days nothing in the
    /// closet dresses, or a bag would stop growing before it has something warm. `usable` filters before the warmest
    /// are chosen, so a warmer outfit that can't be used doesn't hide the ones that can. Stated taste and the layer
    /// points are set aside, as on Today's cold days: they must not put a colder outfit first for its color or its cut.
    func warmestFallback(
        from pool: [Item],
        context: OutfitContext,
        mustInclude: Item?,
        beam: Int?,
        where usable: (Outfit) -> Bool = { _ in true }
    ) -> [ScoredOutfit] {
        Self.warmest(
            of: withoutLayerPoints.build(
                from: pool,
                context: context.withoutStatedTaste,
                mustInclude: mustInclude,
                beam: beam,
                acceptingCold: true
            )
            .filter { usable($0.outfit) },
            because: .closet
        )
    }

    /// The same search, ordered without the points a mid layer looser than its jacket costs
    /// (`ScoreWeights.layerFitPoints`): for when the order must not cost warmth or a day's outfit.
    var withoutLayerPoints: OutfitGenerator {
        var plain = self
        plain.scorer.weights.layerFitPoints = 0
        return plain
    }

    /// The warmest of outfits that are all too cold for the day, marked as not warm enough.
    private static func warmest(of tooCold: [ScoredOutfit], because cause: ColdCause) -> [ScoredOutfit] {
        guard let warmest = tooCold.map({ Rules.upperWarmth(of: $0.outfit) }).max() else { return [] }
        return tooCold
            .filter { Rules.upperWarmth(of: $0.outfit) >= warmest - 1 }
            .map { ScoredOutfit(outfit: $0.outfit, breakdown: $0.breakdown, coldCause: cause) }
    }

    /// Every valid outfit from a small pool (e.g. a packed capsule), best first. No beam pruning.
    public func allOutfits(
        from pool: [Item],
        context: OutfitContext,
        mustInclude: Item? = nil,
        minScore: Double = 0
    ) -> [ScoredOutfit] {
        build(from: pool, context: context, mustInclude: mustInclude, beam: nil).filter { $0.score >= minScore }
    }

    /// Other outfits from a small pool to replace `current`, picked to differ from it (and each other), not just
    /// swap its shoes, and finished with the pool's extras.
    public func alternatives(
        to current: Outfit,
        from pool: [Item],
        context: OutfitContext,
        limit: Int = 6
    ) -> [ScoredOutfit] {
        let others = allOutfits(from: pool, context: context).filter { $0.id != current.id }
        return Self.diversified(others, limit: limit, avoiding: [current])
            .map { $0.wearing(Finishing.finish($0.outfit, from: pool, context: context)) }
    }

    /// The same outfit with one piece replaced by another from the closet, best first: every version that passes, or
    /// the best `limit` when one is given. For a layer, an extra or either of two tops, going without it is offered
    /// too when the outfit still works. After a clothes swap the outfit's extras are refitted (`Finishing.refit`):
    /// new shoes get the belt that follows them. `builtAround` is the piece the outfit was asked to include: every
    /// version wears it, and keeps what it was allowed (`Rules.violations`).
    /// `coldCause` is why the outfit is offered though it's too cold, if it is: a version that only changes an extra
    /// is too cold for the same reason. `shown` are the other outfits on the screen the swapped version will take
    /// its place on: a version that can't be shown beside one of them (`cannotBeShown`) isn't offered. `standIn` is
    /// the occasion a stand-in was found as (`ScoredOutfit.standIn`): `context` is then that occasion's, and its
    /// versions are stand-ins too.
    public func swaps(
        replacing piece: Item,
        in outfit: Outfit,
        from closet: [Item],
        context: OutfitContext,
        limit: Int? = nil,
        builtAround asked: Item? = nil,
        coldCause: ColdCause? = nil,
        standIn: Occasion? = nil,
        beside shown: [Outfit] = []
    ) -> [ScoredOutfit] {
        guard limit.map({ $0 > 0 }) ?? true else { return [] }
        guard !piece.category.isExtra else {
            let rest = Outfit(items: outfit.allItems.filter { $0 != piece })
            let others = closet.filter { $0 != piece }
            let more = additions(
                of: piece.category,
                to: rest,
                from: others,
                context: context,
                limit: limit.map { $0 - 1 },
                coldCause: coldCause,
                standIn: standIn
            )
            return (more + [scoredAsWorn(rest, context: context, coldCause: coldCause, standIn: standIn)])
                .filter { keeps(asked, $0) }
        }
        // The replacement takes the piece's place, so of two tops the other stays over or under it.
        let replacements = closet
            .filter { $0.category == piece.category && !outfit.items.contains($0) && Rules.isEligible($0, for: context)
            }
            .map { Outfit(items: outfit.clothes(replacing: piece, with: $0)) }
        // Either of two tops can come off, leaving the other alone.
        let isLayer = [ItemCategory.midLayer, .outerwear].contains(piece.category)
            || (outfit.innerTop != nil && piece.category == .top)
        let withoutLayer = isLayer ? [Outfit(items: outfit.clothes(replacing: piece, with: nil))] : []
        let ranked = (replacements + withoutLayer)
            .filter { context.profile?.rejects($0) != true }
            .filter { Rules.isValid($0, context: context, builtAround: asked) }
            // Nor one that would be an outfit already there: the list would show it twice.
            .filter { version in !shown.contains { $0.id == version.id || Self.cannotBeShown(version, beside: $0) } }
            .map { ScoredOutfit(
                outfit: $0,
                breakdown: scorer.score($0, context: context),
                coldCause: nil,
                standIn: standIn
            ) }
            .sorted(by: Self.ranking(on: context.date))
        // Each version refitted once, and only as far as the limit if there is one, which counts the versions that keep
        // the piece asked for. (A lazy filter's `prefix` walks it twice: every refit ran twice.)
        var kept: [ScoredOutfit] = []
        for version in ranked {
            if let limit, kept.count == limit {
                break
            }
            let refitted = version.wearing(Finishing.refit(
                outfit,
                onto: version.outfit.items,
                from: closet,
                context: context
            ))
            if keeps(asked, refitted) {
                kept.append(refitted)
            }
        }
        return kept
    }

    /// Whether a version still wears the piece its outfit was asked to include ("Outfits with this"), as every
    /// version offered must: it takes the place of an outfit with it. The rules only judge the piece, so swapping it,
    /// going without it, or refitting the extras after another swap (a belt left off with joggers) can each lose it.
    private func keeps(_ asked: Item?, _ version: ScoredOutfit) -> Bool {
        asked.map(version.outfit.contains) ?? true
    }

    /// `acceptingCold` keeps outfits whose only problem is being too cold for the day. `keeping` drops partial outfits
    /// as they're built, before the beam is cut.
    ///
    /// The outfits found are ordered by stated taste either way. `tasteGuidesSearch` also lets it choose which
    /// partial outfits survive the beam; without it the same outfits are found whatever was stated, which is what
    /// packing needs: a day covered before a color was avoided must still be covered after.
    ///
    /// `isAskedFor` says the person chose `mustInclude` ("Outfits with this"), so the rules judge it as asked for
    /// (`Rules.violations`). Packing and the gap finder only try a piece out, and their outfits are checked again
    /// without it.
    ///
    /// `asked` steers the beam to the outfits closest to that context's occasion (`Closeness`), for a search that
    /// stands in for it. The outfits are still those valid for `context`, and scored as it.
    func build(
        from pool: [Item],
        context: OutfitContext,
        mustInclude: Item?,
        beam: Int?,
        acceptingCold: Bool = false,
        tasteGuidesSearch: Bool = false,
        isAskedFor: Bool = false,
        closeTo asked: OutfitContext? = nil,
        keeping: (Outfit) -> Bool = { _ in true }
    ) -> [ScoredOutfit] {
        var eligible = pool.filter { Rules.isEligible($0, for: context) }
        // Before a top asked for narrows them to itself: its partners over or under it come from all of them.
        var tops = eligible.filter { $0.category == .top }
        if let must = mustInclude {
            guard Rules.isEligible(must, for: context) else { return [] }
            // A top tried from outside the pool (a piece in a shop, one in the laundry) takes either role too.
            if must.category == .top, !tops.contains(must) {
                tops.append(must)
            }
            eligible.removeAll { $0.category == must.category }
            eligible.append(must)
        }
        tops.sort { $0.id < $1.id }
        var byCategory = Dictionary(grouping: eligible, by: \.category)
        for key in byCategory.keys {
            byCategory[key]?.sort { $0.id < $1.id }
        }
        if let must = mustInclude {
            switch must.category {
            case .top, .bottom: byCategory[.onePiece] = []
            case .onePiece: byCategory[.top] = []
                byCategory[.bottom] = []
            default: break
            }
        }
        let pool = { (c: ItemCategory) in byCategory[c] ?? [] }

        var partials: [[Item]] = pool(.onePiece).map { [$0] }
        for top in pool(.top) {
            for bottom in pool(.bottom) {
                partials.append([top, bottom])
            }
        }
        let searchContext = tasteGuidesSearch ? context : context.withoutStatedTaste
        let guide = asked.map { Closeness(asked: $0, tasteGuidesSearch: tasteGuidesSearch, shoes: pool(.shoes)) }
        func pruned(_ partials: [[Item]], to beam: Int?, exactly: Bool = false) -> [[Item]] {
            prune(partials, context: searchContext, beam: beam, withinBeam: exactly, closeTo: guide, keeping: keeping)
        }
        partials = pruned(partials, to: beam)
        partials = pruned(extend(partials, with: pool(.shoes), optional: false), to: beam)
        partials = pruned(
            extend(partials, with: pool(.midLayer), optional: mustInclude?.category != .midLayer),
            to: beam
        )
        let wearsJacket = mustInclude?.category == .outerwear
        var finished = extend(partials, with: pool(.outerwear), optional: !wearsJacket)

        // Two tops are searched apart from one, and each kind of two apart from the other, with a budget of their
        // own (`budget(for:)`), so the outfits found with one top are the ones found before there were pairs, and
        // an open shirt's the ones found before there were henleys over tees. No mid layer goes over a pair, so
        // that step is skipped.
        finished += Layering.Kind.allCases.flatMap { kind -> [[Item]] in
            let pairBeam = beam.map { max(1, $0 / Self.budget(for: kind).beamDivisor) }
            let pairs = layeredPairs(kind, of: tops, around: mustInclude, context: searchContext, beam: beam)
            var layered = pruned(extend(pairs, with: pool(.bottom), optional: false), to: pairBeam, exactly: true)
            layered = pruned(extend(layered, with: pool(.shoes), optional: false), to: pairBeam, exactly: true)
            return extend(layered, with: pool(.outerwear), optional: !wearsJacket)
        }

        return finished
            .map(Outfit.init(items:))
            .filter { outfit in
                guard context.profile?.rejects(outfit) != true else { return false }
                let asked = isAskedFor ? mustInclude : nil
                let violations = Rules.violations(of: outfit, context: context, builtAround: asked)
                return acceptingCold ? violations == [.tooCold] : violations.isEmpty
            }
            .map { ScoredOutfit(outfit: $0, breakdown: scorer.score($0, context: context)) }
            .sorted(by: Self.ranking(on: context.date))
    }

    private func extend(_ partials: [[Item]], with options: [Item], optional: Bool) -> [[Item]] {
        var result: [[Item]] = optional ? partials : []
        for partial in partials {
            for option in options {
                result.append(partial + [option])
            }
        }
        return result
    }

    static let keptPerShoes = 3

    /// Best score first, ties by ID. Stable, for packing, where the same inputs must give the same bag.
    static func ranking(_ a: ScoredOutfit, _ b: ScoredOutfit) -> Bool {
        a.rankScore != b.rankScore ? a.rankScore > b.rankScore : a.id < b.id
    }

    /// Best score first, ties shuffled by the day: outfits that score the same take turns from one day to the next,
    /// instead of the lowest item IDs (often the same pair of shoes) winning every tie.
    static func ranking(on date: Date) -> @Sendable (ScoredOutfit, ScoredOutfit) -> Bool {
        let day = Int((date.timeIntervalSince1970 / 86400).rounded(.down))
        return { a, b in
            guard a.rankScore == b.rankScore else { return a.rankScore > b.rankScore }
            let (keyA, keyB) = (tieBreakKey(a.id, day: day), tieBreakKey(b.id, day: day))
            return keyA != keyB ? keyA < keyB : a.id < b.id
        }
    }

    /// FNV-1a over the day and the outfit: the same on every launch, unlike `Hasher`.
    static func tieBreakKey(_ id: String, day: Int) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in "\(day)|\(id)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3
        }
        return hash
    }
}

extension OutfitGenerator {
    /// How much two outfits share, 0...1, weighted by how much each piece makes an outfit look different: the top and
    /// trousers do; the same shoes or jacket on two days is normal.
    static func jaccard(_ a: Outfit, _ b: Outfit) -> Double {
        let ia = Set(a.items), ib = Set(b.items)
        let weight = { (items: Set<Item>) in items.map { Self.distinctness($0.category) }.reduce(0, +) }
        let union = weight(ia.union(ib))
        return union > 0 ? weight(ia.intersection(ib)) / union : 0
    }

    private static func distinctness(_ category: ItemCategory) -> Double {
        switch category {
        case .top, .onePiece: 3
        case .bottom: 2
        case .midLayer, .outerwear: 1.5
        case .shoes, .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory: 1
        }
    }
}
