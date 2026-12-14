import FitEngine
import Foundation

/// What Today says in words about the suggestions, or the lack of them.
extension TodayModel {
    /// Said above the suggestions when the warmest that can be shown is too cold for the day. On "Outfits with
    /// this" that can be the piece's doing: the closet has warm enough outfits, none of them with it.
    static func coldNote(for suggestions: [ScoredOutfit], coolestC: Double, unit: TemperatureUnit) -> String? {
        switch suggestions.first?.coldCause {
        case nil:
            nil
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
        let missing = Rules.missingBasics(in: closet).map { category in
            switch category {
            case .top: "tops"
            case .bottom: "bottoms"
            default: "shoes"
            }
        }
        guard !missing.isEmpty else { return "Nothing in your closet suits this occasion and weather yet." }
        // The app's text is English, so the list is too, whatever the phone's language.
        let list = missing.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        return "Add \(list) to see your first outfit. An outfit is a top and bottoms, or a one-piece, with shoes."
    }

    /// Whether the closet can't make any outfit yet, whatever the day: the way forward is adding clothes.
    static func needsMoreClothes(_ closet: [Item]) -> Bool {
        !Rules.missingBasics(in: closet).isEmpty
    }
}
