import Foundation

/// An sRGB color with components in 0...1.
public struct RGB: Hashable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Parses `#RRGGBB` or `RRGGBB`.
    public init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") {
            s.removeFirst()
        }
        guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
        r = Double((value >> 16) & 0xFF) / 255
        g = Double((value >> 8) & 0xFF) / 255
        b = Double(value & 0xFF) / 255
    }

    public var hex: String {
        func byte(_ c: Double) -> Int {
            Int((min(max(c, 0), 1) * 255).rounded())
        }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

/// Perceptual color space (Björn Ottosson's OKLab). Distances here track how different colors look.
public struct OKLab: Hashable, Sendable {
    public var L: Double
    public var a: Double
    public var b: Double

    public init(L: Double, a: Double, b: Double) {
        self.L = L
        self.a = a
        self.b = b
    }

    public init(_ rgb: RGB) {
        let r = OKLab.linearize(rgb.r), g = OKLab.linearize(rgb.g), b = OKLab.linearize(rgb.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        self.b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    }

    public func distance(to other: OKLab) -> Double {
        let dL = L - other.L, da = a - other.a, db = b - other.b
        return (dL * dL + da * da + db * db).squareRoot()
    }

    public var lch: OKLCH {
        var h = atan2(b, a) * 180 / .pi
        if h < 0 {
            h += 360
        }
        return OKLCH(L: L, C: (a * a + b * b).squareRoot(), h: h)
    }

    /// Back to sRGB, each channel clamped to 0...1 when it falls outside the gamut.
    public var rgb: RGB {
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(L - 0.0894841775 * a - 1.2914855480 * b, 3)
        return RGB(
            r: OKLab.encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            g: OKLab.encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            b: OKLab.encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
        )
    }

    static func linearize(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }

    private static func encode(_ c: Double) -> Double {
        let clamped = min(max(c, 0), 1)
        return clamped <= 0.0031308 ? 12.92 * clamped : 1.055 * pow(clamped, 1 / 2.4) - 0.055
    }
}

/// How a color behaves when styling an outfit.
public enum Neutrality: Equatable, Sendable {
    /// Black, white, greys, near-greys: go with anything.
    case neutral
    /// Navy, denim, camel, khaki, olive, chocolate: muted colors that style like neutrals.
    case softNeutral
    /// A real color that has to harmonize with the other colors in the outfit.
    case chromatic
}

/// OKLab in polar form: lightness, chroma (colorfulness), hue in degrees.
public struct OKLCH: Hashable, Sendable {
    public var L: Double
    public var C: Double
    public var h: Double

    public var neutrality: Neutrality {
        if C < 0.035 {
            return .neutral
        }
        guard C < 0.10 else { return .chromatic }
        if L < 0.40 {
            return .softNeutral
        } // navy, chocolate, dark olive
        if (40 ... 135).contains(h) {
            return .softNeutral
        } // camel, khaki, tan, olive
        if (215 ... 275).contains(h), C < 0.09 {
            return .softNeutral
        } // denim, chambray, light blue
        return .chromatic
    }

    public init(L: Double, C: Double, h: Double) {
        self.L = L
        self.C = C
        self.h = h
    }

    public var lab: OKLab {
        let radians = h * .pi / 180
        return OKLab(L: L, a: C * cos(radians), b: C * sin(radians))
    }

    /// Shortest angular distance between two hues, 0...180.
    public static func hueDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }
}
