public struct ScoreWeights: Equatable, Sendable {
    public var color = 0.28
    public var pattern = 0.12
    public var formality = 0.15
    public var occasion = 0.12
    public var weather = 0.18
    public var shoes = 0.12
    /// Whether the pieces' aesthetics mix (`OutfitScorer.styleCoherence`): enough that pieces from aesthetics that
    /// don't belong together lose to ones that do. No more than 0.16: from 0.17 it outweighs the weather score's
    /// share for rain, and the fixture closet's rainy-day suggestions take in a look with no rain jacket
    /// (`rainyDaysAlwaysBringAJacketThatKeepsWaterOut`).
    public var style = 0.16
    public var fit = 0.06
    public var statement = 0.06
    public var novelty = 0.12
    /// Most points your reactions can add to or take from the total. Added on top of the 0...100 blend, so an outfit
    /// scores the same with no profile as with a profile that has no opinion about it. Not capped at 100: good
    /// outfits all score in the high 90s, and a cap would leave a like almost no room to count. The app shows a word,
    /// not the number (`MatchRating`).
    public var learnedPoints = 8.0
    /// Most points the taste you stated (`StylePreferences`) can move an outfit up or down the ranking
    /// (`ScoreBreakdown.ranked`). It never changes `total`: what you said reorders outfits, but an outfit is as good a
    /// match, and as fit to pack, as it was.
    public var statedPoints = 6.0
    /// Most points a mid layer looser than the jacket over it takes from the ranking: all of them two or more cuts
    /// looser, half one cut looser. It never changes `total`, so the only warm stack in a closet is as good a match,
    /// and as fit to pack, as before. A cost in the order rather than a rule, because a relaxed hoodie under a regular
    /// work jacket can be all a closet has for a 5° day, and that day must still get it. Set aside when nothing is
    /// warm enough, and when choosing what goes in a bag; the days are dressed from the bag with them.
    public var layerFitPoints = 6.0

    public init() {}
}
