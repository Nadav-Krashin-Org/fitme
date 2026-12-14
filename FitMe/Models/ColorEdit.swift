import FitEngine

/// The item screen's change to a piece's colors, waiting to be saved with its other edits. Kept apart from the
/// edited item: a studio photo that lands while the screen is open replaces the measured colors, and must neither
/// take the owner's pick with it nor be undone by the save.
enum ColorEdit: Equatable {
    /// Nothing picked on this screen: the piece keeps the colors it has, the owner's or the photo's.
    case unchanged
    /// The owner's colors, main first.
    case picked([ItemColor])
    /// "Use the photo's colors": the owner's are cleared, and the latest photo's count again.
    case reset

    /// The two colors' shares when a second is picked. The second's is over a quarter, so it's shown on the piece and
    /// found by the closet's filter (`Item.significantColors`).
    private static let mainShare = 0.7
    private static let secondShare = 0.3

    /// The owner's pick of one or two families, stored as the families' swatches.
    static func pick(main: ColorFamily, second: ColorFamily?) -> ColorEdit {
        guard let second, second != main else { return .picked([ItemColor(hex: main.swatchHex)]) }
        return .picked([
            ItemColor(hex: main.swatchHex, proportion: mainShare),
            ItemColor(hex: second.swatchHex, proportion: secondShare),
        ])
    }

    /// The colors the screen shows for `record` while this edit waits.
    func colors(of record: ItemRecord) -> [ItemColor] {
        switch self {
        case .unchanged: record.item.colors
        case let .picked(colors): colors
        case .reset: record.photoColors
        }
    }

    /// Whether the screen shows the owner's colors, so the picker can offer the photo's instead.
    func isOwnerPick(on record: ItemRecord) -> Bool {
        switch self {
        case .unchanged: record.ownerColors != nil
        case .picked: true
        case .reset: false
        }
    }

    func save(to record: ItemRecord) {
        switch self {
        case .unchanged: break
        case let .picked(colors): record.ownerColors = colors.map(StoredColor.init)
        case .reset: record.ownerColors = nil
        }
    }
}
