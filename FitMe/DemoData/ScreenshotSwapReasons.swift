#if STAGING
import FitEngine
import Foundation
import SwiftData

/// "Not for today" on show: started with `-FitMeScreenshots -FitMeSwapReasons`, Staging only. On top of the stage's
/// demo closet and steady weather, it sends one piece to the laundry and turns down one outfit, both one swap away
/// from Today's first Formal card, so that card's swaps leave out versions for every kind of reason: the laundry, a
/// card already on screen, turned down, a piece the day rules out, and an outfit that doesn't work. It also sends to
/// the laundry an extra of a kind it has (a belt, when it can), so that kind's swap or "Add a …" lists it. Pick Formal
/// on Today to see it: the demo closet's Formal cards are close enough to one another for a swap to
/// repeat one.
enum ScreenshotSwapReasons {
    static let launchArgument = "-FitMeSwapReasons"
    static let occasion = Occasion.formal

    /// Only on the screenshot stage, whose demo closet it is staged on: the store it opens and the seeding go by
    /// this one check.
    static func isActive(in arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(launchArgument) && arguments.contains(ScreenshotStage.launchArgument)
    }

    /// What the stage changes: the piece sent to the laundry, the outfit turned down, and the extra sent to the
    /// laundry, if the card has one to swap.
    struct Plan: Equatable {
        let laundry: Item
        let turnedDown: Outfit
        var laundryExtra: Item?
    }

    /// The kinds of extra the stage looks to send one of to the laundry, in that order.
    static let extraKinds: [ItemCategory] = [.belt, .bag, .watch, .jewelry]

    /// Two of the first card's versions left out for a piece the day rules out: the new piece of one goes to the
    /// laundry, and the other is turned down. Only a pair after which the same card is still first and its swaps
    /// leave out versions for every kind of reason; turning one down changes how its pieces rank. Nil when no pair
    /// of the first few does.
    @MainActor
    static func plan(for today: TodayModel, closet: [Item], profile: StyleProfile) async -> Plan? {
        today.occasion = occasion
        await today.refresh(closet: closet, profile: profile)
        guard let card = today.suggestions.first else { return nil }
        let rows = leftOut(of: card, in: today, closet: closet, profile: profile)
            .filter { $0.reason.group == SwapReason.tooDressy.group }
            .prefix(8)
        for washing in rows {
            guard let laundry = washing.version.outfit.items.first(where: { !card.outfit.contains($0) }) else {
                continue
            }
            for declined in rows where !declined.version.outfit.contains(laundry) {
                var plan = Plan(laundry: laundry, turnedDown: declined.version.outfit)
                guard await showsEveryReason(plan, on: card.id, in: today, closet: closet, profile: profile) else {
                    continue
                }
                plan.laundryExtra = laundryExtra(for: today, closet: closet)
                if plan.laundryExtra != nil,
                   await showsEveryReason(plan, on: card.id, in: today, closet: closet, profile: profile) {
                    return plan
                }
                plan.laundryExtra = nil
                return plan
            }
        }
        return nil
    }

    /// An extra of the first kind in `extraKinds` the closet has another of, besides any the first card wears: the
    /// one sent to the laundry, so that extra's swap, or "Add a …" for a kind the card goes without, lists it under
    /// "Not for today". In the laundry is said before any other reason. `today` is as the plan leaves it.
    @MainActor
    static func laundryExtra(for today: TodayModel, closet: [Item]) -> Item? {
        guard let card = today.suggestions.first else { return nil }
        return extraKinds.lazy.compactMap { kind in
            closet.first { $0.category == kind && $0.isAvailable && !card.outfit.extras.contains($0) }
        }.first
    }

    /// Every version left out of the swaps of `card`'s extras, and of adding one of a kind it goes without.
    @MainActor
    static func extrasLeftOut(of card: ScoredOutfit, in today: TodayModel, closet: [Item], profile: StyleProfile)
        -> [LeftOut] {
        let swaps = card.outfit.extras.flatMap { extra in
            today.swapOptions(replacing: extra, in: card.outfit, closet: closet, profile: profile).leftOut
        }
        let additions = Finishing.order.flatMap { kind in
            today.additionOptions(of: kind, to: card.outfit, closet: closet, profile: profile).leftOut
        }
        return swaps + additions
    }

    /// Every version left out of `card`'s swaps, for all its clothes.
    @MainActor
    static func leftOut(of card: ScoredOutfit, in today: TodayModel, closet: [Item], profile: StyleProfile)
        -> [LeftOut] {
        card.outfit.items.flatMap { piece in
            today.swapOptions(replacing: piece, in: card.outfit, closet: closet, profile: profile).leftOut
        }
    }

    /// Searches Today as the stage's first launch would (`today`, with the stage's weather), then makes the plan's
    /// changes to the closet and the profile in `context`.
    @MainActor
    @discardableResult
    static func stage(into context: ModelContext, today: TodayModel) async -> Plan? {
        let records = (try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []
        let recorder = FeedbackRecorder(context: context)
        await today.loadWeather()
        guard let plan = await plan(for: today, closet: records.map(\.item), profile: recorder.profile()) else {
            return nil
        }
        for laundry in [plan.laundry, plan.laundryExtra].compactMap(\.self) {
            records.first { $0.itemID == laundry.id }?.isAvailable = false
        }
        recorder.record(.disliked, for: plan.turnedDown)
        try? context.save()
        return plan
    }

    @MainActor
    private static func showsEveryReason(
        _ plan: Plan,
        on cardID: String,
        in today: TodayModel,
        closet: [Item],
        profile: StyleProfile
    ) async -> Bool {
        let washing = Set([plan.laundry, plan.laundryExtra].compactMap { $0?.id })
        let closet = closet.map { item in
            var item = item
            if washing.contains(item.id) {
                item.isAvailable = false
            }
            return item
        }
        var profile = profile
        profile.record(.disliked, for: plan.turnedDown, on: .now)
        await today.refresh(closet: closet, profile: profile)
        guard let card = today.suggestions.first, card.id == cardID else { return false }
        let groups = Set(leftOut(of: card, in: today, closet: closet, profile: profile).map(\.reason.group))
        guard groups == [0, 1, 2, 3, 4] else { return false }
        guard let extra = plan.laundryExtra else { return true }
        return extrasLeftOut(of: card, in: today, closet: closet, profile: profile)
            .contains { $0.reason == .inTheLaundry && $0.version.outfit.extras.contains { $0.id == extra.id } }
    }
}
#endif
