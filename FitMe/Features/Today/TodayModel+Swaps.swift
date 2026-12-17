import FitEngine
import Foundation

extension TodayModel {
    /// A list on this screen that an outfit's detail is opened from, as it was then. The detail swaps only in that
    /// list: a newer one can show the same clothes for another occasion (as a stand-in), or have none of them.
    enum ShownList: Equatable {
        /// Today's suggestions, from the search counted `search` (`shownSearch`).
        case suggestions(search: Int)
        /// The stylist's picks, from the request counted `request`.
        case picks(request: Int)

        var isSuggestions: Bool {
            if case .suggestions = self {
                true
            } else {
                false
            }
        }
    }

    /// The suggestions on screen now.
    var shownSuggestions: ShownList {
        .suggestions(search: shownSearch)
    }

    /// The stylist's picks on screen now. A refresh of the suggestions that lands after them leaves them be: it
    /// cleared the picks when it began, so these were asked for since.
    var shownPicks: ShownList {
        .picks(request: shownPicksRequest)
    }

    /// Whether the outfit (by its clothes) is in the list a detail was opened on, and that list is still on screen:
    /// where a swap made in the detail lands. Only in that list: the suggestions and the picks can show the same
    /// clothes, and a new list can too.
    func isShown(_ outfit: Outfit, in list: ShownList) -> Bool {
        guard isCurrent(list) else { return false }
        return switch list {
        case .suggestions: suggestions.contains { $0.id == outfit.id }
        case .picks: stylistPicks.contains { $0.outfit.id == outfit.id }
        }
    }

    /// Whether the list a detail was opened on is still on screen. Picks only while they are shown: a refresh
    /// clears them, and the request that made them is then gone with them.
    func isCurrent(_ list: ShownList) -> Bool {
        switch list {
        case let .suggestions(search):
            search == shownSearch
        case let .picks(request):
            if case .picked = stylist {
                request == shownPicksRequest
            } else {
                false
            }
        }
    }

    /// Whether an edited version still wears the piece "Outfits with this" builds around. A detail can show its
    /// outfit without it (sent to the laundry from there) while the suggestions are searched again; an extra added
    /// then, or applied, would leave the card without the piece it was asked for.
    func keepsAnchor(_ version: ScoredOutfit) -> Bool {
        anchor.map(version.outfit.contains) ?? true
    }

    /// Whether a piece's detail row offers a swap. Not the piece "Outfits with this" builds around: it was asked
    /// for, so no other is offered in its place and it isn't left off. Offering a swap and then finding nothing
    /// would read as if the closet were short.
    func offersSwaps(of piece: Item) -> Bool {
        piece != anchor
    }

    /// Versions of an outfit with one piece changed, for today's occasion and weather: what `swapOptions` offers.
    func swaps(
        replacing piece: Item,
        in outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil,
        listedIn list: ShownList? = nil
    ) -> [ScoredOutfit] {
        swapOptions(
            replacing: piece, in: outfit, closet: closet, profile: profile, scoredFor: scoredFor, listedIn: list
        ).offered
    }

    /// Every version of an outfit with one piece changed, for today's occasion and weather: offered, or left out
    /// with its reason ("Not for today"). On "Outfits with this" they are judged as the outfit was, so one whose
    /// layer got a jacket over it can still change its shoes.
    ///
    /// `scoredFor` is the day the outfit was suggested for, when its detail holds one: the versions are scored
    /// for that day, not for controls changed since, so the detail explains them by what they were scored with.
    /// What was turned down is read as it is now: `profile`, and the cards hidden with ✕ since (`dismissed`), which
    /// a search under way may not have in its profile yet.
    ///
    /// A version takes the outfit's place in its list (`list`, the suggestions when not given), so it is judged
    /// beside the other outfits there now, and only those: one that would be a second tee over a long sleeve there
    /// (`OutfitGenerator.cannotBeShown`), or one of them again, is left out and can't be swapped in. A pick's swaps
    /// go into the picks, so a suggestion doesn't hold them back.
    ///
    /// A stand-in's versions are found as the occasion it was (`ScoredOutfit.standIn`), and are stand-ins too. An extra
    /// it wears that went to the laundry since leaves its versions, unless the card swapped it in anyway
    /// (`ScoredOutfit.forcedExtras`).
    func swapOptions(
        replacing piece: Item,
        in outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil,
        listedIn list: ShownList? = nil
    ) -> SwapOptions {
        let shown = shown(outfit, in: list)
        return generator.swapOptions(
            replacing: piece,
            in: outfit,
            from: closet,
            context: dressed(scoredFor ?? context(profile: profile), as: shown?.standIn),
            rejected: profile.rejectedOutfitIDs.union(dismissed),
            builtAround: anchor,
            coldCause: shown?.coldCause,
            standIn: shown?.standIn,
            beside: listed(list).filter { $0.id != outfit.id },
            forcedIn: shown.map { Set($0.forcedExtras.keys) } ?? []
        )
    }

    /// Swaps `chosen`, a version of `original` with one piece changed or an extra added, into the list the detail was
    /// opened on, after judging it again as things are now: `now` is that piece's `swapOptions`, or that kind's
    /// `additionOptions`, found just before, with the closet, what was turned down and the list on screen as they
    /// are. Only if it is still offered, or still left out for the same reasons and can be swapped in. The version
    /// that went in, as judged now (its pieces as the closet has them); nil when none did.
    @discardableResult
    func applySwap(_ chosen: ScoredOutfit, judgedNow now: SwapOptions, for original: Outfit, in list: ShownList)
        -> ScoredOutfit? {
        let same = { (version: ScoredOutfit) in version.outfit.compositionID == chosen.outfit.compositionID }
        let fresh = now.offered.first(where: same)
            ?? now.leftOut.first { same($0.version) && $0.isTappable }?.version
        guard let fresh, fresh.forcedFor == chosen.forcedFor, fresh.forcedExtras == chosen.forcedExtras,
              replace(original, with: fresh, in: list)
        else {
            return nil
        }
        return fresh
    }

    /// Versions of an outfit with an extra of a kind it goes without, for today's occasion and weather: what
    /// `additionOptions` offers.
    func additions(
        of kind: ItemCategory,
        to outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil,
        listedIn list: ShownList? = nil
    ) -> [ScoredOutfit] {
        additionOptions(
            of: kind, to: outfit, closet: closet, profile: profile, scoredFor: scoredFor, listedIn: list
        ).offered
    }

    /// Every version of an outfit with an extra of a kind it goes without, for today's occasion and weather: offered,
    /// or left out with its reason ("Not for today"). On "Outfits with this", only those that wear the piece
    /// (`keepsAnchor`). Judged as `swapOptions` judges an extra's.
    func additionOptions(
        of kind: ItemCategory,
        to outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil,
        listedIn list: ShownList? = nil
    ) -> SwapOptions {
        let shown = shown(outfit, in: list)
        let options = generator.additionOptions(
            of: kind,
            to: outfit,
            from: closet,
            context: dressed(scoredFor ?? context(profile: profile), as: shown?.standIn),
            builtAround: anchor,
            coldCause: shown?.coldCause,
            standIn: shown?.standIn,
            beside: listed(list).filter { $0.id != outfit.id },
            forcedIn: shown.map { Set($0.forcedExtras.keys) } ?? []
        )
        return SwapOptions(
            offered: options.offered.filter(keepsAnchor),
            leftOut: options.leftOut.filter { keepsAnchor($0.version) }
        )
    }

    /// The day a suggestion was scored for: the day its search was made for, as the occasion it was found as when
    /// it's a stand-in. What its detail explains it by, and what its swaps are scored for.
    func scoredFor(_ outfit: ScoredOutfit) -> OutfitContext? {
        suggestedFor.map { dressed($0, as: outfit.standIn) }
    }

    /// The outfit in these clothes in its list (the suggestions when not given). Why it is shown though it's too
    /// cold for the day, if it is, and whether it stands in for the occasion: a version of it with another bag is
    /// shown for the same reasons.
    private func shown(_ outfit: Outfit, in list: ShownList?) -> ScoredOutfit? {
        if case .picks = list {
            return stylistPicks.first { $0.outfit.id == outfit.id }?.outfit
        }
        return suggestions.first { $0.id == outfit.id }
    }

    /// The outfits of a list as it is now (the suggestions when not given).
    private func listed(_ list: ShownList?) -> [Outfit] {
        if case .picks = list {
            return stylistPicks.map(\.outfit.outfit)
        }
        return suggestions.map(\.outfit)
    }

    private func dressed(_ context: OutfitContext, as standIn: Occasion?) -> OutfitContext {
        standIn.map(context.dressed(as:)) ?? context
    }
}
