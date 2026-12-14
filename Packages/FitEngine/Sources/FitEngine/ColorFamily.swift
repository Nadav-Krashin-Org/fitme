import Foundation

/// A named color group, coarse enough that "navy chinos with a white shirt" and "navy jeans with a white tee" share
/// the same pairing. Used to learn color preferences and to name colors for people.
public enum ColorFamily: String, Codable, CaseIterable, Sendable {
    case black, charcoal, grey, white
    case navy, denim, beige, brown, camel, khaki, olive
    case pink, red, orange, yellow, green, teal, blue, purple

    public init(_ color: OKLCH) {
        switch color.neutrality {
        case .neutral: self = Self.neutral(lightness: color.L)
        case .softNeutral: self = Self.softNeutral(lightness: color.L, hue: color.h)
        case .chromatic: self = Self.chromatic(hue: color.h)
        }
    }

    private static func neutral(lightness: Double) -> ColorFamily {
        if lightness < 0.3 {
            return .black
        }
        if lightness > 0.9 {
            return .white
        }
        return lightness < 0.55 ? .charcoal : .grey
    }

    private static func softNeutral(lightness: Double, hue: Double) -> ColorFamily {
        if (215 ... 275).contains(hue) {
            return lightness < 0.4 ? .navy : .denim
        }
        if lightness > 0.8 {
            return .beige
        }
        if hue < 75 {
            return lightness < 0.45 ? .brown : .camel
        }
        return lightness > 0.65 ? .khaki : .olive
    }

    private static func chromatic(hue: Double) -> ColorFamily {
        switch hue {
        case ..<15, 345...: .pink
        case ..<45: .red
        case ..<75: .orange
        case ..<115: .yellow
        case ..<170: .green
        case ..<225: .teal
        case ..<285: .blue
        default: .purple
        }
    }
}

public extension ColorFamily {
    /// A typical shade of the family, as a hex color that the engine files under this family: what a learned pairing
    /// is shown in, and what an owner's pick of this family is stored as.
    var swatchHex: String {
        switch self {
        case .black: "#1A1A1A"
        case .charcoal: "#4A4A4C"
        case .grey: "#9A9A9A"
        case .white: "#F5F5F2"
        case .navy: "#1F2A44"
        case .denim: "#6F8FAF"
        case .beige: "#E3D5BC"
        case .brown: "#5C3B26"
        case .camel: "#C19A6B"
        case .khaki: "#C3B091"
        case .olive: "#5A6140"
        case .pink: "#E7A1B0"
        case .red: "#B83A32"
        case .orange: "#D9772E"
        case .yellow: "#E3C04A"
        case .green: "#3F7A52"
        case .teal: "#2F7F7A"
        case .blue: "#3A6EA5"
        case .purple: "#6E4C8C"
        }
    }
}

public extension ItemColor {
    var family: ColorFamily {
        ColorFamily(lch)
    }
}
