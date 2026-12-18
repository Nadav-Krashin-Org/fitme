import Testing
@testable import FitEngine

/// Olive and khaki are dyed close to grey, and a photo (or a studio redraw) can land just on the grey side of the
/// line. An olive camp-collar shirt measured #403F2D was filed as dark grey although its name, read from the photo,
/// said olive.
struct NamedTintTests {
    private func main(_ hex: String, named name: String) -> ColorFamily? {
        NamedTint.colors([ItemColor(hex: hex)], name: name).first?.family
    }

    @Test func anOliveShirtMeasuredJustGreyIsOlive() {
        #expect(ItemColor(hex: "#403F2D").family == .charcoal)
        #expect(main("#403F2D", named: "Olive textured knit camp-collar shirt") == .olive)
        #expect(main("#7B7760", named: "Olive textured knit camp-collar shirt") == .olive)
    }

    @Test func aPaleKhakiMeasuredGreyIsKhaki() throws {
        let hex = "#A8A592"
        #expect(ItemColor(hex: hex).family == .grey)
        let family = try #require(main(hex, named: "Khaki chinos"))
        #expect(family == .khaki)
    }

    @Test func onlyTheNamesFirstColorCounts() {
        #expect(main("#403F2D", named: "Charcoal shirt") == .charcoal)
        #expect(main("#403F2D", named: "Textured knit shirt") == .charcoal)
        #expect(main("#7B7760", named: "White and khaki sneakers") == .grey)
        #expect(main("#7B7760", named: "Sage green olive-trim tee") == .grey)
    }

    @Test func aTrueGreyStaysGreyWhateverItsName() {
        #expect(main("#3B3B3A", named: "Olive shirt") == .charcoal)
        // Blue-grey: the hue isn't olive's.
        #expect(main("#4A4E58", named: "Olive shirt") == .charcoal)
    }

    @Test func aColorAlreadyOliveOrChromaticIsLeftAsMeasured() {
        let measured = [ItemColor(hex: "#5A6140", proportion: 0.7), ItemColor(hex: "#B83A32", proportion: 0.3)]
        #expect(NamedTint.colors(measured, name: "Olive field jacket") == measured)
    }

    /// Only the main color is the one the name describes; the rest, and every share, stay as measured.
    @Test func otherColorsAndSharesAreKept() throws {
        let measured = [ItemColor(hex: "#403F2D", proportion: 0.8), ItemColor(hex: "#3B3B3A", proportion: 0.2)]
        let read = NamedTint.colors(measured, name: "olive quarter-zip")
        try #require(read.count == 2)
        #expect(read[0].family == .olive)
        #expect(read[0].proportion == 0.8)
        #expect(abs(read[0].lch.L - measured[0].lch.L) < 0.01)
        #expect(read[1] == measured[1])
    }

    @Test func noColorsStayNone() {
        #expect(NamedTint.colors([], name: "Olive shirt").isEmpty)
    }
}
