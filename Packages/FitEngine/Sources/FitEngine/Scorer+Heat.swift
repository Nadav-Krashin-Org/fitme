import Foundation

extension OutfitScorer {
    /// Long trousers in the heat, where shorts would do: the most that is left of the weather score, or nil when
    /// this isn't that case and the piece is judged by its comfort band alone (`pieceFit`). Nadav, who runs warm, was
    /// shown long drawstring pants as a great match on a day he dresses as 34°; the band calls light trousers
    /// (chinos, drawstring pants, joggers: warmth 2) comfortable up to there.
    ///
    /// Only on days shorts are the usual choice (`shortsOccasions`): at the office, a dinner or a date long trousers
    /// are the right choice in any heat and keep their band. Not skirts, which leave the legs bare. The curve is the
    /// one for light trousers; heavier ones get the lower of it and their own band, so jeans are never the better
    /// choice than chinos in the heat. Their bands end lower, so that only changes them above 33°. The fabric's
    /// seasonal fit (`Fabric.seasonalFit`) applies on the curve as it does in the band: flannel-lined chinos lose to
    /// cotton ones.
    ///
    /// At `lightTrousersFarTooWarm` (above 33°) an outfit whose blend is perfect in every other way stays below great
    /// (`MatchRating`). The user's own liking (`ScoreWeights.learnedPoints`) can still lift it there, as it can an
    /// outfit with a style clash: it is their taste. Never a rule: some closets and some days have no shorts.
    static func longTrousersHeatFit(_ item: Item, feelsLike t: Double, occasion: Occasion) -> Double? {
        guard item.category == .bottom, item.warmth >= 2, !item.isSkirt, shortsOccasions.contains(occasion),
              t > lightTrousersComfortableTo
        else { return nil }
        let over = t - lightTrousersComfortableTo
        let left = lightTrousersHeatSteps.first { over <= $0.degreesOver }?.left ?? lightTrousersFarTooWarm
        return left * (item.fabric?.seasonalFit(feelsLike: t) ?? 1)
    }

    /// Where people wear shorts when it's hot: everyday and travel days, and a run, a hike or the beach. Smart
    /// casual and dates let shorts in, but chinos are as right there at 32° as at 22°.
    static let shortsOccasions = Finishing.activeOccasions.union([.casual, .travel])

    /// Light long trousers are as good as shorts up to here.
    static let lightTrousersComfortableTo = 29.0

    /// What is left of the weather score up to so many degrees past that: the same two steps other pieces take past
    /// their bands (0.7, then 0.4), taken in half the distance, since trousers stay on all day and can't be opened or
    /// rolled up.
    static let lightTrousersHeatSteps: [(degreesOver: Double, left: Double)] = [(2, 0.7), (4, 0.4)]

    /// What is left beyond the steps: above 33°.
    static let lightTrousersFarTooWarm = 0.2
}
