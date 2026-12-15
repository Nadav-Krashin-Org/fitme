import FitEngine

/// The Closet's tops under a heading for each sleeve length. The owner, 2026-12-15: "Closet should also group tops
/// by sleeve length, not only the matching engine."
enum TopsBySleeve: CaseIterable {
    case short, long, sleeveless
    /// A top whose name and type don't say, and whose owner hasn't: "White shirt", "Blue mesh jersey".
    case other

    var title: String {
        switch self {
        case .short: Sleeve.short.title
        case .long: Sleeve.long.title
        case .sleeveless: Sleeve.sleeveless.title
        case .other: "Other tops"
        }
    }

    init(_ sleeve: Sleeve?) {
        switch sleeve {
        case .short: self = .short
        case .long: self = .long
        case .sleeveless: self = .sleeveless
        case nil: self = .other
        }
    }

    /// The tops in their groups, in the order of the cases, each in the order it came in. A group with no tops is
    /// left out, so it gets no heading.
    static func groups<Top>(of tops: [Top], sleeve: (Top) -> Sleeve?) -> [(group: TopsBySleeve, tops: [Top])] {
        let grouped = Dictionary(grouping: tops) { TopsBySleeve(sleeve($0)) }
        return allCases.compactMap { group in grouped[group].map { (group, $0) } }
    }
}
