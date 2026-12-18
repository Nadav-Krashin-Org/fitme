import FitEngine
import SwiftUI

extension Occasion {
    var title: String {
        switch self {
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
}

extension Workout {
    var title: String {
        switch self {
        case .run: "Run"
        case .gym: "Gym or yoga"
        }
    }
}

extension TemperatureFeel {
    var title: String {
        switch self {
        case .runsVeryCold: "Always cold"
        case .runsCold: "A bit cold"
        case .average: "Average"
        case .runsWarm: "A bit warm"
        case .runsVeryWarm: "Always warm"
        }
    }

    var symbol: String {
        switch self {
        case .runsVeryCold: "snowflake"
        case .runsCold: "thermometer.snowflake"
        case .average: "thermometer.medium"
        case .runsWarm: "thermometer.sun"
        case .runsVeryWarm: "sun.max"
        }
    }

    /// Settings' example at a familiar temperature: what the choice changes, in plain words. Both temperatures are
    /// converted from Celsius, so in Fahrenheit the second is what FitMe really dresses for (64°), not 59° plus a
    /// converted offset.
    func example(in unit: TemperatureUnit) -> String {
        let at = 15.0
        let dressedFor = at + offsetC
        let effect = switch self {
        case .runsVeryCold: ": a coat sooner, and an extra layer."
        case .runsCold: ": a layer more than most people."
        case .average: ", just as the forecast says."
        case .runsWarm: ": a layer less than most people."
        case .runsVeryWarm: ": tees and shorts sooner."
        }
        return "At \(unit.format(at)), FitMe dresses you for \(unit.format(dressedFor))" + effect
    }

    /// For Claude, which picks among outfits already dressed for this.
    var stylistNote: String? {
        let degrees = Int(abs(offsetC))
        return switch self {
        case .average: nil
        case .runsVeryCold, .runsCold: "The user feels the cold: dress them as for about \(degrees)°C colder."
        case .runsWarm, .runsVeryWarm: "The user runs warm: dress them as for about \(degrees)°C warmer."
        }
    }
}

extension MatchRating {
    var title: String {
        switch self {
        case .great: "Great match"
        case .good: "Good match"
        case .fair: "Fair match"
        }
    }
}

extension ScoredOutfit {
    /// What a card or a swap option shows where the match is. A stand-in's rating is for the occasion it was found
    /// as, which nobody asked for: it shows none, whatever it scored.
    var matchTitle: String {
        standIn == nil ? rating.title : "Closest you have"
    }
}

extension Palette {
    var title: String {
        switch self {
        case .neutral: "Neutral"
        case .balanced: "Mixed"
        case .colorful: "Colorful"
        }
    }
}

extension ItemCategory {
    var title: String {
        switch self {
        case .outerwear: "Outerwear"
        case .midLayer: "Layers"
        case .top: "Tops"
        case .onePiece: "Dresses & one-pieces"
        case .bottom: "Bottoms"
        case .shoes: "Shoes"
        case .bag: "Bags"
        case .hat: "Hats"
        case .scarf: "Scarves"
        case .belt: "Belts"
        case .watch: "Watches"
        case .jewelry: "Jewelry"
        case .accessory: "Other accessories"
        }
    }

    /// What a piece of this category is in an outfit, as the outfit's detail labels it.
    var role: String {
        switch self {
        case .top: "Top"
        case .onePiece: "One-piece"
        case .bottom: "Bottoms"
        case .midLayer: "Layer over the top"
        case .outerwear: "Jacket or coat"
        case .shoes: "Shoes"
        case .bag: "Bag"
        case .hat: "Hat"
        case .scarf: "Scarf"
        case .belt: "Belt"
        case .watch: "Watch"
        case .jewelry: "Jewelry"
        case .accessory: "Accessory"
        }
    }

    /// The SF Symbol for a piece without a photo. Nil for bottoms: there is no trousers symbol, so `CategoryGlyph`
    /// draws one.
    var symbolName: String? {
        switch self {
        case .outerwear, .midLayer: "hanger"
        case .top: "tshirt"
        case .onePiece: "figure.stand.dress"
        case .bottom: nil
        case .shoes: "shoe"
        case .bag: "handbag"
        case .hat: "hat.cap"
        case .scarf: "wind"
        case .belt: "minus.rectangle"
        case .watch: "watch.analog"
        case .jewelry: "diamond"
        case .accessory: "eyeglasses"
        }
    }
}

extension ItemColor {
    var swiftUIColor: Color {
        let rgb = RGB(hex: hex) ?? RGB(r: 0.5, g: 0.5, b: 0.5)
        return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
    }

    /// Black or white, whichever reads better on top of this color.
    var contrastingColor: Color {
        lab.L > 0.6 ? .black : .white
    }
}

extension ItemPattern {
    var title: String {
        switch self {
        case .solid: "Solid"
        case .textured: "Textured"
        case .stripe: "Stripes"
        case .check: "Check"
        case .floral: "Floral"
        case .graphic: "Graphic"
        case .print: "Print"
        case .other: "Other"
        }
    }
}

extension Fit {
    var title: String {
        rawValue.capitalized
    }
}

extension FitLeaning {
    var title: String {
        switch self {
        case .fitted: "Fitted"
        case .relaxed: "Relaxed"
        }
    }
}

extension Wardrobe {
    /// The choice as Your style offers it.
    var title: String {
        switch self {
        case .menswear: "Men's"
        case .womenswear: "Women's"
        case .both: "Both"
        }
    }

    /// The choice in a sentence: "women's clothes".
    var clothes: String {
        switch self {
        case .menswear: "men's clothes"
        case .womenswear: "women's clothes"
        case .both: "men's and women's clothes"
        }
    }

    /// With women's clothes a first outfit needs only a dress and shoes, said after "a top, bottoms and shoes".
    var dressAndShoes: String? {
        self == .menswear ? nil : "A dress and shoes are enough too."
    }
}

extension MetalTone {
    var title: String {
        switch self {
        case .gold: "Gold"
        case .silver: "Silver"
        case .rose: "Rose gold"
        case .mixed: "Two-tone"
        case .noMetal: "No metal"
        }
    }

    /// What a piece in this metal is drawn as when it has no photo.
    var swatch: [ItemColor] {
        switch self {
        case .gold: [ItemColor(hex: "#CCA954")]
        case .silver: [ItemColor(hex: "#BFC2C7")]
        case .rose: [ItemColor(hex: "#D19E8C")]
        case .mixed: [ItemColor(hex: "#BFC2C7"), ItemColor(hex: "#CCA954")]
        case .noMetal: []
        }
    }
}

extension Fabric {
    var title: String {
        rawValue.capitalized
    }
}

extension StyleTag {
    /// "Sporty" read like the dress code Gym & lounge; the tag is given only to pieces made for exercise, so it's
    /// shown as Workout. The stored value stays "sporty", so no piece's tags change.
    var title: String {
        switch self {
        case .sporty: "Workout"
        default: rawValue.capitalized
        }
    }

    /// The name in text the stylist reads, so it uses the word the person sees.
    var stylistName: String {
        title.lowercased()
    }

    /// What the style looks like, in a few plain words, for someone choosing the ones they lean to.
    var meaning: String {
        switch self {
        case .minimal: "Simple pieces and few colors"
        case .classic: "Timeless cuts and familiar shapes"
        case .street: "Loose layers, sneakers and graphics"
        case .sporty: "Made for running, the gym or training"
        case .preppy: "Collars, chinos and neat knits"
        case .boho: "Loose shapes and earthy prints"
        case .edgy: "Sharp shapes and bold details"
        case .romantic: "Soft fabrics and delicate details"
        case .outdoor: "Practical layers and sturdy shoes"
        case .swim: "Made for the water"
        }
    }
}

extension ColorOpinion {
    /// For VoiceOver, where the chip's look can't say it.
    var spoken: String {
        switch self {
        case .loved: "Love"
        case .fine: "No opinion"
        case .avoided: "Avoid"
        }
    }
}

extension String {
    /// "dark grey" → "Dark grey". `capitalized` would give every word a capital.
    var capitalizingFirstLetter: String {
        prefix(1).uppercased() + dropFirst()
    }
}

/// Labels for the engine's 1–5 scales, matching the definitions given to the tagging model.
enum ScaleLabels {
    static func formality(_ value: Int) -> String {
        switch value {
        case 1: "Gym & lounge"
        case 2: "Casual"
        case 3: "Smart casual"
        case 4: "Dressy"
        default: "Black tie"
        }
    }

    static func warmth(_ value: Int) -> String {
        switch value {
        case 1: "Very light"
        case 2: "Light"
        case 3: "Medium"
        case 4: "Warm"
        default: "Very warm"
        }
    }
}

extension ItemColor {
    /// The family labels and the closet's color filter show: `family`, except a very dark color whose hue still shows.
    /// The engine calls anything under chroma 0.035 neutral, so a navy sweater (#191D28) read as black and a forest
    /// green one (#26382B) as dark grey. Scoring and learning keep `family`.
    var displayFamily: ColorFamily {
        ColorFamily.shown(for: lch)
    }

    /// A plain-language approximation ("navy", "dark green"), for the stylist and accessibility.
    var name: String {
        let shown = displayFamily
        if shown != family {
            // Named for its hue, and dark: navy, brown and olive say so already.
            return [.navy, .brown, .olive].contains(shown) ? shown.name : "dark \(shown.name)"
        }
        guard lch.neutrality == .chromatic else { return family.name }
        if lch.L < 0.45 {
            return "dark \(family.name)"
        }
        if lch.L > 0.8, lch.C < 0.12 {
            return "light \(family.name)"
        }
        return family.name
    }
}

extension Item {
    /// The families the piece is shown and found by (`trustedColors`), each once, main first.
    var shownColorFamilies: [ColorFamily] {
        var families: [ColorFamily] = []
        for family in trustedColors.map(\.displayFamily) where !families.contains(family) {
            families.append(family)
        }
        return families
    }
}

extension ColorFamily {
    /// A dark neutral is named by its hue for display when it's darker than this (OKLab lightness)...
    private static let darkHue = 0.45
    /// ...and colorful for its darkness: chroma at least this share of its lightness, and at least `leastHueChroma`.
    /// The navy and green sweaters measured 0.096 to 0.108; a warm black (#1F1A11) 0.083, a brown biker jacket's
    /// browns 0.05 to 0.07.
    private static let hueShare = 0.09
    private static let leastHueChroma = 0.020

    /// The family shown for a color: the engine's, or by hue for a dark neutral that shows one.
    static func shown(for color: OKLCH) -> ColorFamily {
        guard color.neutrality == .neutral, color.L < darkHue, color.C >= leastHueChroma, color.C >= hueShare * color.L
        else { return ColorFamily(color) }
        return switch color.h {
        case ..<15, 345...: .red
        case ..<75: .brown
        case ..<115: .olive
        case ..<215: .green
        case ...275: .navy
        default: .purple
        }
    }

    var name: String {
        switch self {
        case .charcoal: "dark grey"
        case .denim: "denim blue"
        case .brown: "dark brown"
        default: rawValue
        }
    }

    /// The name where it starts a label: "Dark grey".
    var title: String {
        name.capitalizingFirstLetter
    }

    /// The family's swatch, for showing a learned pairing or a choice of family.
    var swatch: Color {
        ItemColor(hex: swatchHex).swiftUIColor
    }
}

extension Sleeve {
    var title: String {
        switch self {
        case .short: "Short sleeves"
        case .long: "Long sleeves"
        case .sleeveless: "Sleeveless"
        }
    }

    /// The order the item screen and the Closet list them in: the commonest first.
    static let pickerOrder: [Sleeve] = [.short, .long, .sleeveless]
}
