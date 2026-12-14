import Foundation

extension ReplayGrid {
    /// From here a casual day is hot enough that shorts are the usual choice: past where light long trousers are as
    /// good as shorts (`OutfitScorer.lightTrousersComfortableTo`). As the person feels it, as the scorer judges it.
    static let hotDayFromC = 30.0
    /// The cold days on which a mid layer is expected to have a jacket over it, as the person feels them: the rules
    /// that decide whether a jacket goes over a mid layer read the same temperature.
    static let coldDays: ClosedRange<Double> = 3 ... 9

    /// What looks wrong in what one search offered. The day's first outfit is the one Today leads with; the rules,
    /// clashes and layers are checked on every outfit offered, since each is shown.
    static func findings(
        on day: Day,
        offered: [ScoredOutfit],
        context: OutfitContext,
        closet: [Item],
        generator: OutfitGenerator = OutfitGenerator()
    ) -> [Finding] {
        guard let top = offered.first else {
            return [Finding(kind: .noOutfit, day: day, pieces: [], why: "Nothing was offered.")]
        }
        let note = { (kind: FindingKind, outfit: ScoredOutfit, why: String) in
            Finding(kind: kind, day: day, pieces: outfit.outfit.allItems.map(\.name), why: why)
        }
        var found: [Finding] = []
        if let cause = top.coldCause {
            found.append(note(.coldFallback, top, coldWhy(cause)))
        }
        if let why = longTrousersWhy(top, day: day, context: context, closet: closet, generator: generator) {
            found.append(note(.longTrousersInHeat, top, why))
        }
        for outfit in offered {
            if let why = brokenRuleWhy(outfit, day: day, context: context) {
                found.append(note(.brokenRule, outfit, why))
            }
            if let why = greatClashWhy(outfit, context: context) {
                found.append(note(.greatClash, outfit, why))
            }
            if let why = noJacketWhy(outfit, day: day, context: context, closet: closet) {
                found.append(note(.noJacketOverMidLayer, outfit, why))
            }
        }
        return found
    }

    private static func coldWhy(_ cause: ColdCause) -> String {
        switch cause {
        case .closet: "Nothing in the closet is warm enough; these are the warmest."
        case .pieceAskedFor: "The closet has warm enough outfits, but none with this piece."
        }
    }

    /// The rules the search applies, checked again on what it offered: the outfit's own violations, judged with the
    /// piece asked for as the search judged it, and pieces that aren't eligible for the day at all. Being too cold
    /// is no fault of a cold fallback.
    private static func brokenRuleWhy(_ scored: ScoredOutfit, day: Day, context: OutfitContext) -> String? {
        let clothes = Outfit(items: scored.outfit.items)
        var violations = Rules.violations(of: clothes, context: context, builtAround: day.piece)
        if scored.coldCause != nil {
            violations.removeAll { $0 == .tooCold }
        }
        let ineligible = clothes.items.filter { !Rules.isEligible($0, for: context) }
        guard !violations.isEmpty || !ineligible.isEmpty else { return nil }
        let broken = violations.map { "\($0)" } + ineligible.map { "\($0.name) isn't eligible for the day" }
        return "Rules reject it: " + broken.joined(separator: ", ") + "."
    }

    /// A clash scales an outfit perfect in every other way below great (`OutfitScorer.clashScale`); only the
    /// person's own liking should lift it back.
    private static func greatClashWhy(_ scored: ScoredOutfit, context: OutfitContext) -> String? {
        guard scored.rating == .great, scored.breakdown.clash < 1 else { return nil }
        // The kit clash doesn't count on a run, a hike, the beach or a travel day, so the linen is read first.
        let clash = OutfitScorer.wearsLinenUnderAHeavyJacket(scored.outfit, weather: context.dressingWeather)
            ? "linen under a heavy jacket" : "exercise kit beside a refined piece"
        return "Rated great (\(String(format: "%.1f", scored.score))) with a clash: \(clash)."
    }

    /// Long trousers as the bottoms (`OutfitScorer.longTrousersHeatFit` reads them the same way: not a skirt,
    /// warmth 2 and up) on a hot casual day, when an outfit with shorts (warmth 1 or less, as `Rules.isEligible`
    /// reads them) could be had that day: one the rules allow and the person hasn't hidden. Shorts in the closet
    /// aren't enough: with the only outfit they make hidden with ✕, the trousers leading is the person's choice.
    private static func longTrousersWhy(
        _ top: ScoredOutfit,
        day: Day,
        context: OutfitContext,
        closet: [Item],
        generator: OutfitGenerator
    ) -> String? {
        guard day.piece == nil, day.occasion == .casual, context.dressingWeather.feelsLikeC >= hotDayFromC,
              let bottom = top.outfit.bottom, !bottom.isSkirt, bottom.warmth >= 2
        else { return nil }
        let shorts = closet.filter { piece in
            guard piece.category == .bottom, !piece.isSkirt, piece.warmth <= 1 else { return false }
            return !generator.build(from: closet, context: context, mustInclude: piece, beam: generator.beamWidth)
                .isEmpty
        }
        guard !shorts.isEmpty else { return nil }
        return "\(bottom.name) (warmth \(bottom.warmth)) lead, though outfits with shorts suit the day: "
            + names(shorts) + "."
    }

    /// A mid layer with nothing over it on a cold day, when the closet has a jacket that can be worn that day and
    /// makes an outfit over it that the rules allow and the person hasn't hidden. A jacket the rules would turn down
    /// over it (a layer the day doesn't need, a layer too many) is no fault of the outfit without one.
    private static func noJacketWhy(
        _ scored: ScoredOutfit,
        day: Day,
        context: OutfitContext,
        closet: [Item]
    ) -> String? {
        guard coldDays.contains(context.dressingWeather.coolestC), let layer = scored.outfit.midLayer,
              scored.outfit.outerwear == nil
        else { return nil }
        let jackets = closet.filter { jacket in
            guard jacket.category == .outerwear, Rules.isEligible(jacket, for: context) else { return false }
            let covered = Outfit(items: scored.outfit.items + [jacket])
            return Rules.isValid(covered, context: context, builtAround: day.piece)
                && context.profile?.rejects(covered) != true
        }
        guard !jackets.isEmpty else { return nil }
        return "\(layer.name) has nothing over it, though jackets in the closet go over it that day: \(names(jackets))."
    }

    /// The first few names, by id, and how many more.
    private static func names(_ items: [Item]) -> String {
        let shown = 3
        let sorted = items.sorted { $0.id < $1.id }
        let more = sorted.count > shown ? " and \(sorted.count - shown) more" : ""
        return sorted.prefix(shown).map(\.name).joined(separator: ", ") + more
    }
}
