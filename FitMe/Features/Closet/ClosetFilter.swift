import FitEngine
import Foundation

/// What the closet grid shows: a category, a search, and any colors, dress codes, brands and styles picked in Filters.
/// Within one kind, any pick matches ("navy or white"); across kinds, all must match ("navy, and dressy").
struct ClosetFilter: Equatable {
    var category: ItemCategory?
    var search = ""
    var colors: Set<ColorFamily> = []
    /// `Item.formality` levels, 1...5.
    var formality: Set<Int> = []
    var brands: Set<String> = []
    var styles: Set<StyleTag> = []

    /// How many color, dress-code, brand and style picks are active (category and search show for themselves).
    var refinementCount: Int {
        colors.count + formality.count + brands.count + styles.count
    }

    mutating func clearRefinements() {
        colors = []
        formality = []
        brands = []
        styles = []
    }

    func matches(_ item: Item, brand: String?) -> Bool {
        let query = search.trimmingCharacters(in: .whitespaces)
        return (category == nil || item.category == category)
            && (query.isEmpty || item.name.localizedCaseInsensitiveContains(query)
                || brand?.localizedCaseInsensitiveContains(query) == true)
            && (colors.isEmpty || item.trustedColors.contains { colors.contains($0.displayFamily) })
            && (formality.isEmpty || formality.contains(item.formality))
            && (brands.isEmpty || brand.map(brands.contains) == true)
            && (styles.isEmpty || !styles.isDisjoint(with: item.styleTags))
    }

    /// The choices worth offering for a closet: only colors, dress codes, brands and styles it actually has, plus
    /// whatever is picked. A pick whose last piece went (deleted, re-tagged, its color changed) stays on until it's
    /// turned off, so its chip stays too; without it, only Clear, which drops the other picks, could undo it.
    struct Options: Equatable {
        let colors: [ColorFamily]
        let formality: [Int]
        let brands: [String]
        let styles: [StyleTag]

        init(_ pieces: [(item: Item, brand: String?)], keeping picks: ClosetFilter = ClosetFilter()) {
            let families = Set(pieces.flatMap { $0.item.trustedColors.map(\.displayFamily) }).union(picks.colors)
            colors = ColorFamily.allCases.filter(families.contains)
            formality = Set(pieces.map(\.item.formality)).union(picks.formality).sorted()
            brands = Set(pieces.compactMap(\.brand)).union(picks.brands)
                .sorted { $0.localizedCompare($1) == .orderedAscending }
            let tagged = Set(pieces.flatMap(\.item.styleTags)).union(picks.styles)
            styles = StyleTag.allCases.filter(tagged.contains)
        }
    }
}
