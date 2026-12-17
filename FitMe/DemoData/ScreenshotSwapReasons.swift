#if STAGING
import FitEngine
import Foundation
import SwiftData

/// "Not for today" on show: started with `-FitMeScreenshots -FitMeSwapReasons`, Staging only. On top of the stage's
/// demo closet and steady weather, it sends one piece to the laundry and turns down one outfit, both one swap away
/// from Today's first Formal card, so that card's swaps leave out versions for every kind of reason: the laundry, a
/// card already on screen, turned down, a piece the day rules out, and an outfit that doesn't work. Pick Formal on
/// Today to see it: the demo closet's Formal cards are close enough to one another for a swap to repeat one.
enum ScreenshotSwapReasons {
    static let launchArgument = "-FitMeSwapReasons"
    static let occasion = Occasion.formal

    /// Only on the screenshot stage, whose demo closet it is staged on: the store it opens and the seeding go by
    /// this one check.
    static func isActive(in arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(launchArgument) && arguments.contains(ScreenshotStage.launchArgument)
    }

    /// What the stage changes: the piece sent to the laundry, and the outfit turned down.
    struct Plan: Equatable {
        let laundry: Item
        let turnedDown: Outfit
    }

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
                let plan = Plan(laundry: laundry, turnedDown: declined.version.outfit)
                if await showsEveryReason(plan, on: card.id, in: today, closet: closet, profile: profile) {
                    return plan
                }
            }
        }
        return nil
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
        records.first { $0.itemID == plan.laundry.id }?.isAvailable = false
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
        let closet = closet.map { item in
            var item = item
            if item.id == plan.laundry.id {
                item.isAvailable = false
            }
            return item
        }
        var profile = profile
        profile.record(.disliked, for: plan.turnedDown, on: .now)
        await today.refresh(closet: closet, profile: profile)
        guard let card = today.suggestions.first, card.id == cardID else { return false }
        let groups = Set(leftOut(of: card, in: today, closet: closet, profile: profile).map(\.reason.group))
        return groups == [0, 1, 2, 3, 4]
    }
}
#endif
