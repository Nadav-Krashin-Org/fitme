import Testing
@testable import FitEngine

/// An owner's pick of a color family is stored as the family's swatch, so the engine has to read each swatch back as
/// the family it stands for: a brown picked and scored as red would undo the pick.
struct ColorSwatchTests {
    @Test(arguments: ColorFamily.allCases)
    func eachSwatchIsReadAsItsOwnFamily(family: ColorFamily) {
        #expect(ItemColor(hex: family.swatchHex).family == family)
    }
}
