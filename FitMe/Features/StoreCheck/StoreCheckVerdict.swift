import FitEngine

/// What "Before you buy" says about a piece, in plain words: a headline, and a line for each thing worth knowing.
struct StoreCheckVerdict: Equatable {
    let headline: String
    let lines: [String]

    /// New outfits from here up are "a lot".
    static let aLot = 5
    /// How many owned pieces "Like your …" names.
    static let similarNamed = 2

    init(_ check: PurchaseCheck) {
        switch check {
        case .unstyled:
            headline = "FitMe doesn't style this kind of piece yet."
            lines = []
        case let .closetTooThin(missing):
            headline = Self.tooThin(missing)
            lines = []
        case let .judged(fit):
            headline = fit.isExtra ? Self.extraHeadline(fit) : Self.headline(fit)
            lines = Self.lines(fit)
        }
    }

    /// The engine counts looks on typical days, not variety, so a piece that makes no new look isn't called one that
    /// adds nothing: a new overshirt changes how the same looks look.
    private static func headline(_ fit: PurchaseFit) -> String {
        if fit.newOutfits >= aLot {
            return "Adds a lot to your closet"
        }
        if fit.newOutfits > 0 {
            return "Adds a few new outfits"
        }
        if !fit.similar.isEmpty {
            return "You have one like it"
        }
        return fit.goesWith > 0 ? "Goes with what you have" : "Hard to wear with your closet"
    }

    /// As a share of the closet's looks: a count of hundreds says nothing on its own.
    private static func extraHeadline(_ fit: PurchaseFit) -> String {
        let (part, whole) = (fit.goesWith, fit.closetLooks)
        if part == 0 {
            return "Doesn't go with your outfits"
        }
        if 3 * part >= 2 * whole {
            return "Goes with most of your outfits"
        }
        return 3 * part >= whole ? "Goes with about half of your outfits" : "Goes with a few of your outfits"
    }

    private static func lines(_ fit: PurchaseFit) -> [String] {
        let likeYour = fit.similar.prefix(similarNamed).map(\.name.inSentence)
        return [
            // The count says "unlocks", as Insights' best next buy does, so the two screens agree.
            fit.newOutfits > 0 ? "Unlocks \(fit.newOutfits) new \(fit.newOutfits == 1 ? "outfit" : "outfits")" : nil,
            fit.pairsWith.isEmpty ? nil : "Goes with \(fit.pairsWith.count) of your pieces",
            likeYour.isEmpty ? nil : "Like your \(likeYour.joined(separator: " and "))",
            // An extra finishes outfits and gives none, so it never has this line.
            fit.isExtra || fit.rescues.isEmpty ? nil : rescuesLine(fit.rescues.count),
        ].compactMap(\.self)
    }

    private static func rescuesLine(_ count: Int) -> String {
        count == 1
            ? "Gives outfits to 1 piece that's hard to style"
            : "Gives outfits to \(count) pieces that are hard to style"
    }

    /// What to add before FitMe can judge: one missing kind by name ("Add shoes first"), several together.
    private static func tooThin(_ missing: [ItemCategory]) -> String {
        guard missing.count == 1, let only = missing.first else {
            let kinds = missing.map(plural)
            let list = kinds.count > 1
                ? kinds.dropLast().joined(separator: ", ") + " and " + (kinds.last ?? "")
                : kinds.joined()
            return "Add a few more pieces first: FitMe needs \(list) to judge."
        }
        return switch only {
        case .top: "Add a top first: FitMe needs one to put an outfit together."
        default: "Add \(plural(only)) first: FitMe needs them to put an outfit together."
        }
    }

    private static func plural(_ category: ItemCategory) -> String {
        switch category {
        case .top: "tops"
        case .bottom: "bottoms"
        case .shoes: "shoes"
        default: category.title.lowercased()
        }
    }
}
