import FitEngine

/// What the occasions, the dress codes and the styles mean, in plain words: the help behind Today's occasion chips
/// and the closet's dress-code filter. Nadav read the filter's lowest dress code as an occasion Today was missing;
/// a piece's dress code and the day's occasion are different lists, and this says so.
enum DressCodeGuide {
    static let title = "Dress codes and styles"

    static let intro = "A piece's dress code says how dressed-up it is. The occasion you pick on Today says what the "
        + "day is. They aren't the same list."

    /// Above the styles: Nadav read the style Workout (once "Sporty") and the dress code Gym & lounge as one thing.
    static let stylesIntro = "A dress code says how dressed-up a piece is; a style says what kind of piece it is. "
        + "Workout pieces are usually Gym & lounge, but a hoodie or sweats can be Gym & lounge without being made "
        + "for a workout."

    /// What a day of this occasion asks for. Written by hand, not worked out from `Occasion.formalityRange`: that
    /// range is the outfit's average, and the dress-code rules decide more. Each line names the rule it reflects.
    static func asksFor(_ occasion: Occasion) -> String {
        switch occasion {
        // `formalityRange` 1...3 around 2, no dress-code rule (`Rules.suitsDressCode`), and shorts in the heat
        // (`OutfitScorer.shortsOccasions`).
        case .casual:
            "An ordinary day in everyday clothes. Shorts when it's warm."
        // `suitsDressCode`: no sporty or outdoor top, bottoms or shoes, and no graphic tops.
        case .smartCasual:
            "A step up from casual. No workout or hiking tops, trousers or shoes, and no graphic tees."
        // `suitsBusinessCasual`: tops above gym and lounge and not graphic (a plain tee passes; `targetFormality` 3,
        // a collared shirt's, ranks it lower); no shorts or light-wash jeans; shoes above gym and lounge. And no
        // sporty or outdoor top, bottoms or shoes, which is what rules out running shoes.
        case .work:
            "Business casual: collared shirts and fine knits fit best, and no graphic or loud tops. Long "
                + "trousers, a skirt or dark jeans, and no shorts, running shoes or flip-flops."
        // The same dress code as smart casual, with `targetFormality` 3.3 instead of 3.
        case .date:
            "Like smart casual, a little dressier. No workout or hiking tops, trousers or shoes, and no graphic tees."
        // `suitsDressCode`: dressy pieces and dress shoes, none in a casual cloth (`Fabric.isCasualOnly`); menswear
        // also wears a tailored jacket (`requiresJacket`).
        case .formal:
            "A wedding or an evening event: dressy pieces and dress shoes, no denim or fleece. When Your style is set "
                + "to men's clothes, a tailored jacket too."
        // `requiredStyles` [.sporty], an outdoor jacket allowed over it (`Rules.isEligible`), and dressed 6° warmer
        // for a run, 2° for the gym (`OutfitContext.dressingWeather`).
        case .sport:
            "A run or the gym: workout pieces only, with an outdoor jacket on top if it's needed. Dressed lighter "
                + "for a run, since you'll warm up, and a little lighter for the gym or yoga."
        // `requiredStyles` [.outdoor, .sporty], outdoor shoes preferred (`Rules.kitFit`), and dressed 3° warmer.
        case .hike:
            "Outdoors on foot: outdoor or workout pieces only, and hiking shoes when you have them. Dressed a "
                + "little lighter, since you'll warm up on the way."
        // `suitsDressCode`: no outdoor top, bottoms or shoes, and on a warm day no heavy bottoms or boots;
        // sandals preferred (`Rules.kitFit`).
        case .beach:
            "Light and easy: sandals or other light shoes first, no hiking gear, and nothing heavy on the legs or "
                + "feet on a warm day."
        // Casual's range and no dress-code rule, but workout gear beside a refined piece isn't a clash
        // (`OutfitScorer.clash`, `clashFreeOccasions`), and a sporty bag is fine (`Finishing.sportyBagOccasions`).
        case .travel:
            "Like casual, and comfortable gear can go with dressier pieces, like joggers with a fine knit."
        }
    }

    /// The dress codes, lowest first, as `ScaleLabels.formality` names them.
    static let dressCodes = 1 ... 5

    /// Everyday pieces at a dress code, after the scale the tagging model is given (`ClaudeTaggingService`).
    static func examples(ofDressCode level: Int) -> String {
        switch level {
        case 1: "Running tops, joggers, hoodies and sweats."
        case 2: "T-shirts, jeans and sneakers."
        case 3: "A plain button-up, chinos, a knit polo."
        case 4: "A blazer, wool trousers, leather dress shoes."
        default: "A tuxedo, an evening gown, patent shoes."
        }
    }
}
