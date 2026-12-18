import Foundation

extension ReplayGrid {
    /// From here a casual day is hot enough that shorts are the usual choice: past where light long trousers are as
    /// good as shorts (`OutfitScorer.lightTrousersComfortableTo`). As the person feels it, as the scorer judges it.
    static let hotDayFromC = 30.0
    /// The cold days on which a mid layer is expected to have a jacket over it, as the person feels them: the rules
    /// that decide whether a jacket goes over a mid layer read the same temperature.
    static let coldDays: ClosedRange<Double> = 3 ... 9

    /// What looks wrong in what one search offered. The day's first outfit is the one Today leads with; the rules,
    /// clashes and layers are checked on every outfit offered, since each is shown. Stand-ins are checked as the
    /// occasion they were found as, and said to be stand-ins: what the closet lacks is the reason for them (`gap`).
    static func findings(
        on day: Day,
        offered: [ScoredOutfit],
        context: OutfitContext,
        closet: [Item],
        gap: OccasionGap? = nil,
        generator: OutfitGenerator = OutfitGenerator()
    ) -> [Finding] {
        guard let top = offered.first else {
            return [Finding(
                kind: .noOutfit,
                day: day,
                pieces: [],
                why: noOutfitWhy(gap)
            )]
        }
        let note = { (kind: FindingKind, outfit: ScoredOutfit, why: String) in
            Finding(kind: kind, day: day, pieces: outfit.outfit.allItems.map(\.name), why: why)
        }
        let dressed = { (outfit: ScoredOutfit) in outfit.standIn.map(context.dressed(as:)) ?? context }
        var found: [Finding] = []
        if let standIn = top.standIn {
            found.append(note(.closestOutfits, top, standInWhy(standIn, gap: gap)))
        }
        let excused = Excused(
            day: day,
            searchedAs: dressed(top),
            closestTo: top.standIn == nil ? nil : context,
            closet: closet,
            generator: generator
        )
        // Each note is for the pass that found the outfit, and only when that pass had its turn (`Excused`):
        // otherwise the outfit is a rule broken, said as one below.
        if let cause = top.coldCause, excused.cold() {
            found.append(note(.coldFallback, top, coldWhy(cause)))
        }
        if let warm = offered.first(where: { isWarmCoatFound($0, context: dressed($0), asked: day.piece) }),
           excused.warmCoat() {
            found.append(note(
                .warmUnderCoat,
                warm,
                "Nothing passes every rule; the closest wear the warm coat asked for over what it needs, a little "
                    + "warm for the day."
            ))
        }
        if let light = offered.first(where: { $0.coldCause == nil && Rules.isTooLightUnderCoat($0.outfit) }),
           excused.lightUnderCoat() {
            found.append(note(
                .tooLightUnderCoat,
                light,
                "Nothing passes every rule; the closest have a piece too light for their warm coat."
            ))
        }
        if let why = longTrousersWhy(top, day: day, context: dressed(top), closet: closet, generator: generator) {
            found.append(note(.longTrousersInHeat, top, why))
        }
        for outfit in offered {
            if let why = brokenRuleWhy(outfit, day: day, context: dressed(outfit), excused: excused) {
                found.append(note(.brokenRule, outfit, why))
            }
            if let why = greatClashWhy(outfit, context: dressed(outfit)) {
                found.append(note(.greatClash, outfit, why))
            }
            if let why = noJacketWhy(outfit, day: day, context: dressed(outfit), closet: closet) {
                found.append(note(.noJacketOverMidLayer, outfit, why))
            }
        }
        return found
    }

    /// "Closest outfits (as Date): the closet has no bottoms, shoes or tailored jackets for the occasion."
    private static func standInWhy(_ occasion: Occasion, gap: OccasionGap?) -> String {
        "Closest outfits (as \(name(of: occasion)))" + (gap.map { ": " + gapWhy($0) } ?? "") + "."
    }

    /// The replay's own words for an occasion, as the app's chips name it.
    private static func name(of occasion: Occasion) -> String {
        switch occasion {
        case .casual: "Casual"
        case .smartCasual: "Smart casual"
        case .work: "Work"
        case .date: "Date"
        case .formal: "Formal"
        case .sport: "Sport"
        case .hike: "Hike"
        case .beach: "Beach"
        case .travel: "Travel"
        }
    }

    /// What the closet lacks for the occasion, when that is why Today's search found nothing (`ReplayGrid.run` works
    /// it out once per occasion). "Outfits with this" is judged by the piece asked for, so it has no gap.
    private static func noOutfitWhy(_ gap: OccasionGap?) -> String {
        "Nothing was offered" + (gap.map { ": " + gapWhy($0) } ?? "") + "."
    }

    /// "the closet has no bottoms for the occasion; its shoes for it are in the laundry"
    private static func gapWhy(_ gap: OccasionGap) -> String {
        switch gap {
        case let .missing(kinds, inLaundry) where kinds.isEmpty:
            "the closet's \(names(of: inLaundry)) for the occasion are in the laundry"
        case let .missing(kinds, inLaundry):
            "the closet has no \(names(of: kinds, joinedBy: "or")) for the occasion"
                + (inLaundry.isEmpty ? "" : "; its \(names(of: inLaundry)) for it are in the laundry")
        case .nothingGoesTogether:
            "the closet's pieces for the occasion don't make an outfit together"
        }
    }

    /// "bottoms, shoes or tailored jackets". Only menswear formal asks for a mid layer: its tailored jacket.
    private static func names(of kinds: [ItemCategory], joinedBy word: String = "and") -> String {
        let names = kinds.map { kind in
            switch kind {
            case .top: "tops"
            case .bottom: "bottoms"
            case .onePiece: "one-pieces"
            case .shoes: "shoes"
            case .midLayer: "tailored jackets"
            case .outerwear: "jackets"
            case .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory: "extras"
            }
        }
        guard let last = names.last, names.count > 1 else { return names.joined() }
        return names.dropLast().joined(separator: ", ") + " \(word) " + last
    }

    private static func coldWhy(_ cause: ColdCause) -> String {
        switch cause {
        case .closet: "Nothing in the closet is warm enough; these are the warmest."
        case .pieceAskedFor: "The closet has warm enough outfits, but none with this piece."
        }
    }

    /// The rules the search applies, checked again on what it offered: the outfit's own violations, judged with the
    /// piece asked for as the search judged it, and pieces that aren't eligible for the day at all. Being too cold
    /// is no fault of a cold fallback, a piece too light for its warm coat none of the closest outfits on a day
    /// nothing passes every rule, and a little warmth none of a warm coat asked for over what it needs: each only
    /// when no pass of the search before its own found anything (`Excused`).
    private static func brokenRuleWhy(
        _ scored: ScoredOutfit,
        day: Day,
        context: OutfitContext,
        excused: Excused
    ) -> String? {
        let clothes = Outfit(items: scored.outfit.items)
        var violations = Rules.violations(of: clothes, context: context, builtAround: day.piece)
        let excuse = { (rules: [Violation], when: () -> Bool) in
            if violations.contains(where: rules.contains), when() {
                violations.removeAll(where: rules.contains)
            }
        }
        if scored.coldCause != nil {
            excuse([.tooCold, .tooLightUnderCoat], excused.cold)
        }
        if Rules.isWarmCoatWithWhatItNeeds(clothes, context: context) {
            excuse([.tooWarm, .unneededLayer], excused.warmCoat)
        }
        excuse([.tooLightUnderCoat], excused.lightUnderCoat)
        let ineligible = clothes.items.filter { !Rules.isEligible($0, for: context) }
        guard !violations.isEmpty || !ineligible.isEmpty else { return nil }
        let broken = violations.map { "\($0)" } + ineligible.map { "\($0.name) isn't eligible for the day" }
        return "Rules reject it: " + broken.joined(separator: ", ") + "."
    }

    /// Whether the warm-coat pass found it (`Leniency.warmUnderCoat`): not marked cold, a warm coat over what it
    /// needs, and a rule let go.
    private static func isWarmCoatFound(_ scored: ScoredOutfit, context: OutfitContext, asked: Item?) -> Bool {
        scored.coldCause == nil && Rules.isWarmCoatWithWhatItNeeds(scored.outfit, context: context)
            && !Rules.violations(of: scored.outfit, context: context, builtAround: asked).isEmpty
    }

    /// When each pass of Today's search that lets a rule go had its turn (`OutfitGenerator.Leniency`): each is
    /// tried only when the ones before it found nothing, so an outfit that breaks a rule is the closet's lack only
    /// when no earlier pass finds anything. Each search is made only when an outfit offered needs it, and once.
    final class Excused {
        private let day: Day
        private let context: OutfitContext
        private let asked: OutfitContext?
        private let closet: [Item]
        private let generator: OutfitGenerator
        private var searched: [OutfitGenerator.Leniency: Bool] = [:]

        /// Searched as Today searched the day: as `context` (the occasion a stand-in was found as), steered to
        /// `asked` for a stand-in.
        init(
            day: Day,
            searchedAs context: OutfitContext,
            closestTo asked: OutfitContext?,
            closet: [Item],
            generator: OutfitGenerator
        ) {
            self.day = day
            self.context = context
            self.asked = asked
            self.closet = closet
            self.generator = generator
        }

        private var asksForWarmCoat: Bool {
            day.piece.map { $0.category == .outerwear && $0.warmth >= Rules.warmCoatFrom } ?? false
        }

        /// A warm coat asked for over what it needs, a little warm for the day (`Leniency.warmUnderCoat`).
        func warmCoat() -> Bool {
            asksForWarmCoat && !finds(.none)
        }

        /// A piece too light for its warm coat (`Leniency.lightUnderCoat`).
        func lightUnderCoat() -> Bool {
            !finds(.none) && !(asksForWarmCoat && finds(.warmUnderCoat))
        }

        /// Too cold for the day, maybe over a piece too light for its coat (`Leniency.cold`).
        func cold() -> Bool {
            !finds(.lightUnderCoat) && !(asksForWarmCoat && finds(.warmUnderCoat))
        }

        private func finds(_ leniency: OutfitGenerator.Leniency) -> Bool {
            if let known = searched[leniency] {
                return known
            }
            let found = generator.findsOutfits(
                from: closet,
                context: context,
                mustInclude: day.piece,
                closestTo: asked,
                accepting: leniency
            )
            searched[leniency] = found
            return found
        }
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
    /// Casual as the outfits were found: a hot run or hike the closet can't dress offers casual stand-ins, judged as
    /// those (`context` is theirs).
    private static func longTrousersWhy(
        _ top: ScoredOutfit,
        day: Day,
        context: OutfitContext,
        closet: [Item],
        generator: OutfitGenerator
    ) -> String? {
        guard day.piece == nil, context.occasion == .casual, context.dressingWeather.feelsLikeC >= hotDayFromC,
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
