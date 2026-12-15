import FitEngine
import Foundation

/// What Today says in words about the suggestions, or the lack of them.
extension TodayModel {
    /// Said above the suggestions when the warmest that can be shown is too cold for the day. On "Outfits with
    /// this" that can be the piece's doing: the closet has warm enough outfits, none of them with it. Of stand-ins
    /// only these outfits are spoken for: the closet can hold warmer pieces that the occasion they were found as
    /// can't wear (a hoodie on a date), so it isn't said that nothing in it is warm enough.
    static func coldNote(for suggestions: [ScoredOutfit], coolestC: Double, unit: TemperatureUnit) -> String? {
        switch suggestions.first?.coldCause {
        case nil:
            nil
        case _ where suggestions.first?.standIn != nil:
            "None of these is warm enough for \(unit.format(coolestC)). These are the warmest."
        case .closet:
            "Nothing in your closet is warm enough for \(unit.format(coolestC)). A winter coat would cover it; "
                + "these are the warmest you have."
        case .pieceAskedFor:
            "No outfit with this piece is warm enough for \(unit.format(coolestC)). These are the warmest it makes."
        }
    }

    /// Under the temperature, when the user's setting changes what they're dressed for: "Dressed for 12° · you feel the
    /// cold".
    static func feelNote(feelsLikeC: Double, feel: TemperatureFeel, unit: TemperatureUnit) -> String? {
        guard feel != .average else { return nil }
        let why = feel.offsetC < 0 ? "you feel the cold" : "you run warm"
        return "Dressed for \(unit.format(feelsLikeC + feel.offsetC)) · \(why)"
    }

    /// Why there are no suggestions: what the closet is missing, or else that nothing suits the occasion and weather.
    static func noSuggestionsMessage(closet: [Item]) -> String {
        let missing = Rules.missingBasics(in: closet).map(plainName)
        guard !missing.isEmpty else { return "Nothing in your closet suits this occasion and weather yet." }
        return "Add \(list(missing)) to see your first outfit. An outfit is a top and bottoms, or a one-piece, "
            + "with shoes."
    }

    /// Why there are no suggestions, as the empty card says it. When Today's search found nothing because the closet
    /// lacks what the occasion takes, that comes after the missing basics: with no shoes at all, adding clothes is
    /// the way forward whatever the occasion. Said only of the closet, occasion and wardrobe it was found for: while
    /// the search for another occasion, or for shoes back from the laundry, is out, the general line stands.
    /// "Outfits with this" is judged by its piece, so it isn't asked.
    func emptyMessage(closet: [Item], profile: StyleProfile) -> String {
        guard !Self.needsMoreClothes(closet), let found = closetGap, found.context.occasion == occasion,
              found.context.wardrobe == Wardrobe(chosen: profile.preferences.wardrobe),
              Self.hasSameClothes(closet, found.closet)
        else { return Self.noSuggestionsMessage(closet: closet) }
        return Self.gapMessage(found.gap, occasion: occasion, wardrobe: found.context.wardrobe)
    }

    /// Whether the clothes are tagged and in the laundry as they were: all a gap reads. Not wear, which changes
    /// without a new search, nor extras.
    private static func hasSameClothes(_ closet: [Item], _ other: [Item]) -> Bool {
        let clothes = { (items: [Item]) in items.filter(\.category.isCore).sorted { $0.id < $1.id } }
        let (now, then) = (clothes(closet), clothes(other))
        return now.count == then.count && zip(now, then).allSatisfy { $0.hasSameTags(as: $1) }
    }

    /// Said above stand-ins (`ScoredOutfit.standIn`): what the closet lacks for the occasion asked for, as the empty
    /// card would say it. Read from the gap found with these outfits, so it is about the outfits on screen.
    var standInNote: String? {
        guard suggestions.first?.standIn != nil, let found = closetGap else { return nil }
        return Self.gapMessage(found.gap, occasion: found.context.occasion, wardrobe: found.context.wardrobe)
    }

    /// What keeps a stand-in from the occasion asked for, first in its detail: "Not Formal: it takes dress shoes."
    /// Nil for any other outfit.
    func shortfall(of outfit: ScoredOutfit) -> String? {
        guard outfit.standIn != nil, let found = closetGap else { return nil }
        return Self.shortfall(found.gap, occasion: found.context.occasion, wardrobe: found.context.wardrobe)
    }

    /// What the closet lacks for the occasion, on any day (`Rules.occasionGap`), in the occasion's own words: "dress
    /// shoes" for Formal, "workout shoes" for a run. What it has but is in the laundry isn't said to be missing.
    static func gapMessage(_ gap: OccasionGap, occasion: Occasion, wardrobe: Wardrobe) -> String {
        guard case let .missing(kinds, inLaundry) = gap else { return noMatchMessage(occasion) }
        guard !kinds.isEmpty else { return laundry(inLaundry, occasion: occasion, wardrobe: wardrobe, "Your") + "." }
        let lacking = switch occasion {
        case .formal: "Nothing in your closet is dressy enough for Formal yet"
        case .sport, .hike: "Nothing in your closet is made for \(occasion.inASentence) yet"
        default: "Nothing in your closet is right for \(occasion.title) yet"
        }
        return lacking + ": " + takes(kinds, inLaundry: inLaundry, occasion: occasion, wardrobe: wardrobe) + "."
    }

    /// The same, said of one of the closest outfits: what it isn't, then why. "Not Formal: it takes dress trousers,
    /// and your dress shoes are in the laundry."
    static func shortfall(_ gap: OccasionGap, occasion: Occasion, wardrobe: Wardrobe) -> String {
        let not = switch occasion {
        case .formal: "Not Formal: "
        case .sport, .hike: "Not made for \(occasion.inASentence): "
        default: "Not right for \(occasion.title): "
        }
        guard case let .missing(kinds, inLaundry) = gap else {
            return not + noMatchMessage(occasion).lowercasingFirstLetter
        }
        guard !kinds.isEmpty
        else { return not + laundry(inLaundry, occasion: occasion, wardrobe: wardrobe, "your") + "." }
        return not + takes(kinds, inLaundry: inLaundry, occasion: occasion, wardrobe: wardrobe) + "."
    }

    /// "it takes dress trousers, and your dress shoes are in the laundry"
    private static func takes(
        _ kinds: [ItemCategory],
        inLaundry: [ItemCategory],
        occasion: Occasion,
        wardrobe: Wardrobe
    ) -> String {
        "it takes " + pieces(kinds, occasion: occasion, wardrobe: wardrobe, inTheLaundry: false)
            + (inLaundry.isEmpty ? "" : ", " + laundry(inLaundry, occasion: occasion, wardrobe: wardrobe, "and your"))
    }

    /// "Your dress shoes are in the laundry"
    private static func laundry(
        _ kinds: [ItemCategory],
        occasion: Occasion,
        wardrobe: Wardrobe,
        _ start: String
    ) -> String {
        start + " " + pieces(kinds, occasion: occasion, wardrobe: wardrobe, inTheLaundry: true) + " are in the laundry"
    }

    /// Every kind is there, but no outfit of them passes the rules.
    private static func noMatchMessage(_ occasion: Occasion) -> String {
        switch occasion {
        case .formal: "Your dressy pieces don't make a Formal outfit together yet."
        case .sport: "Your workout pieces don't make an outfit together yet."
        case .hike: "Your outdoor and workout pieces don't make an outfit together yet."
        default: "Your pieces that are right for \(occasion.title) don't make an outfit together yet."
        }
    }

    /// "dress trousers and a blazer or suit jacket", "workout tops and shoes", "tops for work".
    private static func pieces(
        _ kinds: [ItemCategory],
        occasion: Occasion,
        wardrobe: Wardrobe,
        inTheLaundry: Bool
    ) -> String {
        switch occasion {
        case .formal: list(kinds.map { dressyName($0, wardrobe: wardrobe, inTheLaundry: inTheLaundry) })
        case .sport: "workout " + list(kinds.map(plainName))
        case .hike: "outdoor or workout " + list(kinds.map(plainName))
        default: list(kinds.map(plainName)) + " for \(occasion.inASentence)"
        }
    }

    /// Formal's pieces as a dress code names them. Only menswear formal asks for a mid layer: its tailored jacket,
    /// one of which is wanted, where all of them can be in the laundry.
    private static func dressyName(_ kind: ItemCategory, wardrobe: Wardrobe, inTheLaundry: Bool) -> String {
        let isMenswear = wardrobe == .menswear
        return switch kind {
        case .top: isMenswear ? "dress shirts" : "dressy tops"
        case .bottom: isMenswear ? "dress trousers" : "dressy trousers or skirts"
        case .shoes: "dress shoes"
        case .midLayer: inTheLaundry ? "blazers and suit jackets" : "a blazer or suit jacket"
        default: plainName(kind)
        }
    }

    private static func plainName(_ kind: ItemCategory) -> String {
        switch kind {
        case .top: "tops"
        case .bottom: "bottoms"
        case .onePiece: "one-pieces"
        case .shoes: "shoes"
        case .midLayer: "mid layers"
        case .outerwear: "jackets"
        case .bag, .hat, .scarf, .belt, .watch, .jewelry, .accessory: "extras"
        }
    }

    /// The app's text is English, so the list is too, whatever the phone's language.
    private static func list(_ words: [String]) -> String {
        words.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }

    /// Whether the closet can't make any outfit yet, whatever the day: the way forward is adding clothes.
    static func needsMoreClothes(_ closet: [Item]) -> Bool {
        !Rules.missingBasics(in: closet).isEmpty
    }
}

/// What the closet lacked when Today's search found nothing, and the closet and day it was found for.
struct ClosetGap {
    let gap: OccasionGap
    let closet: [Item]
    let context: OutfitContext
}

private extension String {
    /// For a sentence said after another's start: every one here starts with a common word.
    var lowercasingFirstLetter: String {
        prefix(1).lowercased() + dropFirst()
    }
}
