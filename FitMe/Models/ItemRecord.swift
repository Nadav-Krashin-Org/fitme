import FitEngine
import Foundation
import SwiftData

/// A closet item as stored on device. The styling engine never sees this type; it works on `Item` values.
@Model
final class ItemRecord: StudioPhotoHolding {
    @Attribute(.unique) var itemID: String
    var name: String
    var category: ItemCategory
    var subcategory: String?
    var colors: [StoredColor]
    var pattern: ItemPattern
    var formality: Int
    var warmth: Int
    var fit: Fit
    var isStatement: Bool
    var styleTags: [StyleTag]
    var waterResistant: Bool
    /// Nil for items tagged before fabric was recorded.
    var fabric: Fabric?
    /// The metal a watch or a piece of jewelry shows. Nil when it isn't known, as for items from before it was
    /// recorded.
    var metal: MetalTone?
    var isAvailable: Bool
    var wearCount: Int
    var lastWorn: Date?
    var addedAt: Date

    /// Original photo (JPEG) and the item cut out on a transparent square (PNG). Stored outside the database file.
    @Attribute(.externalStorage) var photo: Data?
    /// A photo of the piece's back (JPEG), shown beside the front on its screen. Its pattern, and whether it's a
    /// statement, are read from it (`backLook`); the piece's colors and every other tag stay the front's. Nil when
    /// there isn't one, as for every piece from before it could be added.
    @Attribute(.externalStorage) var backPhoto: Data?
    /// Which back photo is stored: new each time one is kept (`BackPhotoEditor`), so a reading that was started on
    /// a photo since replaced or removed is recognised and dropped. Nil without a back photo, and for one kept
    /// before backs were read.
    var backPhotoRevision: String?
    /// What was read from the back photo (`backReading`). Written only by the reading, the two together. Nil until
    /// the photo is read, as for every piece from before backs were.
    var backPattern: ItemPattern?
    var backIsStatement: Bool?
    /// What the owner said the back looks like on the item screen (`ownerBackLook`), when the reading was wrong or
    /// couldn't be made. Written only by that choice, the two together; they win over the reading, as `ownerColors`
    /// do over the measured colors. Nil when not set.
    var ownerBackPattern: ItemPattern?
    var ownerBackIsStatement: Bool?
    /// The cutout shown: the phone's, or the studio photo (see `StudioPhotoHolding`). Pieces from before studio
    /// photos have only this.
    @Attribute(.externalStorage) var cutout: Data?
    @Attribute(.externalStorage) var originalCutout: Data?
    @Attribute(.externalStorage) var studioCutout: Data?
    @Attribute(.externalStorage) var studioSource: Data?
    var studioSourceIsCrop: Bool?
    var studioNeckline: String?
    var studioState: StudioState?
    var studioFailure: String?
    var studioResent: Bool?
    /// `StudioAttempt` as JSON text (see `StudioPhotoHolding.attempt`).
    var studioAttempt: String?
    /// The colors the phone measured, kept once a studio photo's replace them (`StudioPhotoHolding.phoneColors`).
    var phoneColors: [StoredColor]?
    /// The colors the owner picked on the item screen, when the photo's were wrong (a brown jacket measured black).
    /// They win over `colors`, which always hold the latest photo's measurement, so clearing them goes back to that.
    /// Nil when not set, as for every piece from before they could be.
    var ownerColors: [StoredColor]?
    /// The sleeve length the owner chose on the item screen, when the name doesn't say it or says it wrong
    /// (`Item.sleeve`). Written only by that choice: re-tagging and a product photo leave it. Nil when not set, as for
    /// every piece from before it could be.
    var ownerSleeve: Sleeve?
    /// SHA-256 of the photo this item was created from, so adding the same photo again is skipped.
    var sourceFingerprint: String?
    /// Set when the item was matched to its product page online.
    var brand: String?
    var productURL: URL?

    init(item: Item, photo: Data? = nil, cutout: Data? = nil, addedAt: Date = .now) {
        itemID = item.id
        name = item.name
        category = item.category
        subcategory = item.subcategory
        colors = item.colors.map(StoredColor.init)
        pattern = item.pattern
        formality = item.formality
        warmth = item.warmth
        fit = item.fit
        isStatement = item.isStatement
        styleTags = item.styleTags.sorted { $0.rawValue < $1.rawValue }
        waterResistant = item.waterResistant
        fabric = item.fabric
        metal = item.metal
        ownerSleeve = item.ownerSleeve
        isAvailable = item.isAvailable
        wearCount = item.wearCount
        lastWorn = item.lastWorn
        self.photo = photo
        self.cutout = cutout
        self.addedAt = addedAt
    }

    /// Copies everything the user can edit, but for the sleeve he chose, which only his own choice changes
    /// (`applyEdits`): tags from a shop's page know nothing of it. Identity, photos and wear history stay as they are,
    /// and so does the back's look, which is the back photo's and changes only with it or by the owner's own choice.
    func update(from item: Item) {
        name = item.name
        category = item.category
        subcategory = item.subcategory
        colors = item.colors.map(StoredColor.init)
        pattern = item.pattern
        formality = item.formality
        warmth = item.warmth
        fit = item.fit
        isStatement = item.isStatement
        styleTags = item.styleTags.sorted { $0.rawValue < $1.rawValue }
        waterResistant = item.waterResistant
        fabric = item.fabric
        metal = item.metal
        isAvailable = item.isAvailable
    }

    /// An editor's copy written back: the owner's edits, with the measured colors as they are now. The copy's colors
    /// may be the owner's pick, which is saved apart (`ColorEdit`), and a studio photo that landed while the editor
    /// was open replaced the measured ones after the copy was made.
    func applyEdits(_ item: Item) {
        var edited = item
        edited.colors = photoColors
        update(from: edited)
        ownerSleeve = item.ownerSleeve
    }

    var isJudgedByMetal: Bool {
        item.isJudgedByMetal
    }

    /// Everything a product photo replaces, so it can be put back.
    struct Snapshot {
        /// With the measured colors: the owner's are kept apart, so Undo doesn't make them the measurement.
        let item: Item
        let ownerColors: [StoredColor]?
        let photo: Data?
        let studio: StudioPhotos
        let brand: String?
        let productURL: URL?
    }

    var snapshot: Snapshot {
        Snapshot(
            item: item(colors: colors),
            ownerColors: ownerColors,
            photo: photo,
            studio: studioPhotos,
            brand: brand,
            productURL: productURL
        )
    }

    func restore(_ snapshot: Snapshot) {
        update(from: snapshot.item)
        ownerSleeve = snapshot.item.ownerSleeve
        ownerColors = snapshot.ownerColors
        photo = snapshot.photo
        takeStudio(from: snapshot.studio)
        brand = snapshot.brand
        productURL = snapshot.productURL
    }

    /// The latest photo's colors, whatever the owner picked: what "Use the photo's colors" goes back to.
    var photoColors: [ItemColor] {
        colors.map(\.itemColor)
    }

    /// The piece as it's styled, shown and found: in the owner's colors when he picked them.
    var item: Item {
        item(colors: currentColors)
    }

    /// What Claude read from the back photo. Both fields or neither.
    var backReading: BackLook? {
        get { Self.look(backPattern, backIsStatement) }
        set {
            backPattern = newValue?.pattern
            backIsStatement = newValue?.isStatement
        }
    }

    /// What the owner said the back looks like. Both fields or neither.
    var ownerBackLook: BackLook? {
        get { Self.look(ownerBackPattern, ownerBackIsStatement) }
        set {
            ownerBackPattern = newValue?.pattern
            ownerBackIsStatement = newValue?.isStatement
        }
    }

    /// The look the piece's back goes by in outfits: the owner's, else the reading. Nil without a back photo, and
    /// while its photo is neither read nor described: the piece then counts by its front from both sides. Nil too
    /// for a piece whose back outfits don't count (a bag that was filed as a top when its back was read).
    var backLook: BackLook? {
        guard backPhoto != nil, category.isSeenFromBehind else { return nil }
        return ownerBackLook ?? backReading
    }

    private static func look(_ pattern: ItemPattern?, _ isStatement: Bool?) -> BackLook? {
        guard let pattern, let isStatement else { return nil }
        return BackLook(pattern: pattern, isStatement: isStatement)
    }

    /// The colors the piece goes by: the owner's pick, else the latest photo's.
    var currentColors: [StoredColor] {
        ownerColors ?? colors
    }

    private func item(colors: [StoredColor]) -> Item {
        Item(
            id: itemID,
            name: name,
            category: category,
            subcategory: subcategory,
            colors: colors.map(\.itemColor),
            pattern: pattern,
            formality: formality,
            warmth: warmth,
            fit: fit,
            isStatement: isStatement,
            styleTags: Set(styleTags),
            waterResistant: waterResistant,
            fabric: fabric,
            metal: metal,
            ownerSleeve: ownerSleeve,
            backLook: backLook,
            isAvailable: isAvailable,
            wearCount: wearCount,
            lastWorn: lastWorn
        )
    }
}

/// `ItemColor` minus its derived color-space values, which are recomputed from the hex on load.
struct StoredColor: Codable, Hashable {
    var hex: String
    var proportion: Double

    init(_ color: ItemColor) {
        hex = color.hex
        proportion = color.proportion
    }

    var itemColor: ItemColor {
        ItemColor(hex: hex, proportion: proportion)
    }
}

extension ItemRecord {
    var pieceName: String? {
        name
    }
}
