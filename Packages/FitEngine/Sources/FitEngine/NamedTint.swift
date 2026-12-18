import Foundation

/// Olive and khaki are dyed close to grey, and a photo, or a studio redraw of it, can land just on the grey side of
/// the neutral line (`OKLCH.neutrality`): an olive camp-collar shirt measured #403F2D (chroma 0.029) was filed as dark
/// grey, though the name tagging read from the same photo said olive. When a piece's name says olive or khaki and its
/// main color is a grey with that hue, the name decides: the color is given just enough chroma to read as one.
/// Applied to new measurements only; a saved piece's colors are never re-read.
public enum NamedTint {
    /// The least chroma a grey must show to be read as tinted: a true grey (#3B3B3A, 0.002) stays grey whatever
    /// the piece is called.
    private static let leastTint = 0.015
    /// The chroma a tinted grey is given: past the neutral line (0.035), with room for rounding to a hex.
    private static let tintedChroma = 0.04
    /// Olive's and khaki's hues: where the engine files a muted color as olive or khaki (`ColorFamily.softNeutral`).
    private static let hues = 75.0 ..< 135
    private static let greys: Set<ColorFamily> = [.black, .charcoal, .grey]
    private static let tinted: Set<ColorFamily> = [.olive, .khaki]

    /// Words that name a color. Only the first one in a name says the piece's main color: "White and khaki
    /// sneakers" are white.
    private static let colorWords: Set<String> = [
        "black", "white", "grey", "gray", "charcoal", "navy", "blue", "denim", "beige", "brown", "camel", "khaki",
        "olive", "pink", "red", "orange", "yellow", "green", "teal", "purple", "cream", "ivory", "ecru", "tan", "sage",
        "stone", "sand", "burgundy", "maroon", "rust", "mustard",
    ]

    /// The measured colors as the name reads them: the main one tinted when the name says olive or khaki and it was
    /// measured as a grey of that hue; everything else as measured.
    public static func colors(_ measured: [ItemColor], name: String) -> [ItemColor] {
        guard let main = measured.first, namesOliveOrKhaki(name), let read = tint(main) else { return measured }
        return [read] + measured.dropFirst()
    }

    private static func namesOliveOrKhaki(_ name: String) -> Bool {
        let words = name.lowercased().components(separatedBy: .letters.inverted)
        return words.first(where: colorWords.contains).map { ["olive", "khaki"].contains($0) } ?? false
    }

    /// The color with olive's or khaki's chroma, when it is a grey of their hue that shows a tint. Nil when the
    /// result wouldn't read as olive or khaki, or moved in lightness or hue on its way to a hex.
    private static func tint(_ color: ItemColor) -> ItemColor? {
        let lch = color.lch
        guard greys.contains(color.family), hues.contains(lch.h), lch.C >= leastTint else { return nil }
        let hex = OKLCH(L: lch.L, C: tintedChroma, h: lch.h).lab.rgb.hex
        let read = ItemColor(hex: hex, proportion: color.proportion)
        guard tinted.contains(read.family), abs(read.lch.L - lch.L) < 0.01,
              OKLCH.hueDistance(read.lch.h, lch.h) < 5
        else { return nil }
        return read
    }
}
