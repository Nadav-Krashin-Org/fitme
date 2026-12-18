import FitEngine
import Foundation

/// Why an outfit works, in a sentence or two for the outfit screen. What is true of the outfit is the engine's call
/// (`OutfitScorer.reasons`); this only words it, and every word of it is written here. When the engine has nothing
/// it can say on evidence, nothing is shown: no reason beats a false one.
enum OutfitExplanation {
    /// `context` is the day and occasion the outfit was suggested for. Without one (a saved or worn outfit, one from
    /// the stylist chat) only its colors can be spoken for. `sayingWeather` is false on a trip day, whose card
    /// shows the day's weather and whose outfit was dressed for the middle of it.
    ///
    /// `shortfall` is set for a stand-in (`ScoredOutfit.standIn`), whose `context` is the occasion it was found as:
    /// it is said first ("Not Formal: it takes dress shoes."), and the outfit is never said to be dressed right for
    /// the occasion it was found as. Its weather and colors are spoken for as any outfit's.
    static func text(
        for outfit: Outfit,
        context: OutfitContext?,
        sayingWeather: Bool = true,
        unit: TemperatureUnit,
        shortfall: String? = nil
    ) -> String? {
        let reasons = OutfitScorer.reasons(
            for: outfit,
            context: context,
            sayingWeather: sayingWeather,
            isStandIn: shortfall != nil
        )
        let why = text(for: reasons, unit: unit)
        guard let shortfall else { return why }
        return why.map { shortfall + " " + $0 } ?? shortfall
    }

    /// At most two sentences. With three reasons the weather keeps a sentence to itself, since it is the longest
    /// (the first reason does when the weather isn't among them), and the other two share one, joined by the only
    /// ";" there is: no clause has a colon or a ";" of its own.
    static func text(for reasons: [OutfitReason], unit: TemperatureUnit) -> String? {
        // The first three there are words for: a reason that can't be said (colors whose names don't line up with
        // the engine's) leaves its place to the next.
        let worded = reasons.compactMap { reason in
            clause(for: reason, unit: unit).map { (clause: $0, isWeather: reason.isAboutWeather) }
        }.prefix(OutfitScorer.mostReasons)
        var sentences = worded.map(\.clause)
        if worded.count > 2 {
            let alone = worded.firstIndex(where: \.isWeather) ?? 0
            let rest = worded.indices.filter { $0 != alone }
            let shared = worded[rest[0]].clause + "; " + worded[rest[1]].clause.lowercasingFirstLetter
            sentences = alone < rest[0] ? [worded[alone].clause, shared] : [shared, worded[alone].clause]
        }
        return sentences.isEmpty ? nil : sentences.map { $0 + "." }.joined(separator: " ")
    }

    /// One reason, as the start of a sentence without its full stop. Nil when it can't be said plainly.
    static func clause(for reason: OutfitReason, unit: TemperatureUnit) -> String? {
        switch reason {
        case let .layeredTops(inner, outer, kind):
            // The tee's name starts the sentence as its row has it; the shirt's is in lower case inside it, as a
            // card's title writes "with beige chinos". Only a shirt is "open": a henley is pulled on, and nothing
            // is said of how much of the tee shows under it. A tee over a long sleeve is said the other way
            // round: there the tee is the one that's seen, and the one the card's title names.
            switch kind {
            case .openShirt: "\(inner.name) under the open \(outer.name.inSentence)"
            case .pulledOn: "\(inner.name) under the \(outer.name.inSentence)"
            case .shortOverLong: "\(outer.name) over the \(inner.name.inSentence)"
            }
        case let .colors(neutrals, accents):
            colors(neutrals: neutrals, accents: accents)
        case let .warmEnough(coolestC, comingOff):
            // No "morning" or "as it warms up": on Today the day's range is the rest of the day, and at noon its
            // cool end is the evening.
            "Warm enough for \(unit.format(coolestC))" + (comingOff.map { off in
                ", and for \(unit.format(off.warmestC)) without the \(layers(off))"
            } ?? "")
        case let .lightEnough(warmestC, comingOff):
            "Light enough for \(unit.format(warmestC))" + (comingOff.map { " without the \(layers($0))" } ?? "")
        case let .statedTaste(colors, styles, fit):
            list(
                colors.map(\.name)
                    + styles.map { "\($0.title.lowercased()) pieces" }
                    + (fit.map { ["a \($0.title.lowercased()) cut"] } ?? [])
            ).capitalizingFirstLetter + ", as you chose in Your style"
        case let .sharedStyle(style):
            "All \(style.title.lowercased()) pieces"
        case let .stylesThatMix(first, second):
            "\(first.title) and \(second.title.lowercased()) pieces, which mix well"
        case let .dressCode(occasion):
            "Dressed right for \(occasion.inASentence)"
        case let .shoesGoWith(trousers):
            // Mid-sentence, so "the black jeans"; a proper first word stays: "the Levi's 501" (`inSentence`).
            "Shoes that go with the \(trousers.name.inSentence)"
        }
    }

    /// "Navy and white with a dark red accent", "Navy and white go together easily", "White from top to shoes" (the
    /// clothes and the shoes: extras aren't judged). The names are the ones the pieces' own rows show
    /// (`ItemColor.name`), and the engine sorts colors by its own, finer in places and coarser in others. So a
    /// sentence is given only when the two agree: every color the engine counts as one shows one name (not a forest
    /// green sweater with charcoal trousers, one dark neutral to the engine), and no name covers two of the engine's
    /// colors (not light blue with denim blue).
    private static func colors(neutrals: [[ItemColor]], accents: [[ItemColor]]) -> String? {
        let named = (neutrals + accents).map { Set($0.map(\.name)) }
        guard named.allSatisfy({ $0.count == 1 }), Set(named).count == named.count else { return nil }
        let (neutrals, accents) = (neutrals.compactMap(\.first?.name), accents.compactMap(\.first?.name))
        switch (neutrals.count, accents.count) {
        case (1, 0), (0, 1):
            return "\((neutrals + accents)[0].capitalizingFirstLetter) from top to shoes"
        case (_, 0):
            return "\(list(neutrals).capitalizingFirstLetter) go together easily"
        case (0, _):
            return "\(list(accents).capitalizingFirstLetter) go together"
        case (_, 1):
            let article = "aeiou".contains(accents[0].prefix(1)) ? "an" : "a"
            return "\(list(neutrals).capitalizingFirstLetter) with \(article) \(accents[0]) accent"
        default:
            return "\(list(neutrals).capitalizingFirstLetter) with \(list(accents)) accents"
        }
    }

    private static func layers(_ comingOff: LayersComingOff) -> String {
        list(comingOff.layers.map(\.name.inSentence))
    }

    private static func list(_ words: [String]) -> String {
        words.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }
}

private extension OutfitReason {
    var isAboutWeather: Bool {
        switch self {
        case .warmEnough, .lightEnough: true
        default: false
        }
    }
}

extension Occasion {
    /// The occasion after "Dressed right for", or after "made for" when Today says what the closet lacks for it.
    var inASentence: String {
        switch self {
        case .casual: "a casual day"
        case .smartCasual: "smart casual"
        case .work: "work"
        case .date: "a date"
        case .formal: "a formal event"
        case .sport: "a workout"
        case .hike: "a hike"
        case .beach: "the beach"
        case .travel: "a travel day"
        }
    }
}

private extension String {
    /// For a clause that follows another in one sentence. Every clause here starts with a common word.
    var lowercasingFirstLetter: String {
        prefix(1).lowercased() + dropFirst()
    }
}
