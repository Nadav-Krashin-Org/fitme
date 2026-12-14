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

    /// A heavy coat on a day too mild for it: what is left of the weather score, 1 for any other piece. The demo
    /// closet's Today led with a white tee under the black puffer on a day of 15–22°, as a great match: the warmth
    /// added up (1 + 5 is inside the 4–7 that 15° calls for), layers have no comfort band of their own, and the rule
    /// that keeps heavy coats home starts at 16° (`Rules.isEligible`), so 15° rated it perfect.
    ///
    /// Judged at the coolest part of the day, when a layer is worn. Only outerwear: a heavy mid layer is judged by
    /// the outfit's warmth alone. The coat's fabric isn't judged here, so no lighter jacket's score moves. Never a
    /// rule: a closet whose only jacket is a puffer still dresses a 12° day in it, and a puffer asked for is worn.
    ///
    /// Rain makes a cool day feel colder, and a coat that keeps it out is welcome: on a rainy day a water-resistant
    /// one is comfortable `heavyOuterwearRainAllowance` higher. Without it the fixture closet's rainy 12° day lost
    /// its puffer and offered a denim jacket in its place.
    static func heavyOuterwearFit(_ item: Item, weather: Weather) -> Double {
        guard item.category == .outerwear, let dryCeiling = heavyOuterwearComfortableTo(warmth: item.warmth) else {
            return 1
        }
        let keepsRainOut = weather.isRainy && item.waterResistant
        let over = weather.coolestC - dryCeiling - (keepsRainOut ? heavyOuterwearRainAllowance : 0)
        return heavyOuterwearSteps.first { over <= $0.degreesOver }?.left ?? heavyOuterwearFarTooWarm
    }

    /// The feels-like temperature heavy outerwear is comfortable up to: a puffer or a wool overcoat (warmth 5) to
    /// 10°, a lined jacket (warmth 4) to 14°. Lighter jackets have none.
    static func heavyOuterwearComfortableTo(warmth: Int) -> Double? {
        switch warmth {
        case 5...: 10
        case 4: 14
        default: nil
        }
    }

    static let heavyOuterwearRainAllowance = 4.0

    /// What is left of the weather score up to so many degrees past the ceiling.
    static let heavyOuterwearSteps: [(degreesOver: Double, left: Double)] = [(0, 1), (4, 0.7)]

    /// What is left beyond that: the same as trousers far too warm (`lightTrousersFarTooWarm`), and for the same
    /// reason. At the 0.4 other pieces get past their bands, a tee under a puffer at 15° that is perfect in every
    /// other way scored 92 and was still a great match (`MatchRating`); at 0.2 it is 89.5.
    static let heavyOuterwearFarTooWarm = 0.2
}
