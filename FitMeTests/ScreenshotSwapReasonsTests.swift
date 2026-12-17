import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

/// Tests run in the Debug configuration, which includes the staging-only demo stage. The `-FitMeSwapReasons` stage:
/// Today's first Formal card, on the stage's weather, has a swap left out for every kind of
/// reason, and an extra's swap with one in the laundry, so each can be looked at in the Simulator.
@MainActor
struct ScreenshotSwapReasonsTests {
    /// The stage's weather (`ScreenshotStage`'s steady day).
    private func today() -> TodayModel {
        makeTodayModel(weather: FakeWeather(result: .success(
            DayForecast(feelsLikeNowC: 18, feelsLikeMinC: 15, feelsLikeMaxC: 22, precipitationChance: 0.1, airNowC: 19)
        )))
    }

    @Test func theFirstCardLeavesOutAVersionForEveryKindOfReason() async throws {
        let container = try Persistence.makeInMemoryContainer()
        let context = container.mainContext
        try DemoCloset.load(into: context)

        let plan = try #require(await ScreenshotSwapReasons.stage(into: context, today: today()))

        let closet = try context.fetch(FetchDescriptor<ItemRecord>()).map(\.item)
        #expect(closet.first { $0.id == plan.laundry.id }?.isAvailable == false)
        let profile = FeedbackRecorder(context: context).profile()
        #expect(profile.rejectedOutfitIDs.contains(plan.turnedDown.id))
        let model = today()
        await model.loadWeather()
        model.occasion = ScreenshotSwapReasons.occasion
        await model.refresh(closet: closet, profile: profile)
        let card = try #require(model.suggestions.first)
        let rows = ScreenshotSwapReasons.leftOut(of: card, in: model, closet: closet, profile: profile)
        #expect(Set(rows.map(\.reason.group)) == [0, 1, 2, 3, 4])
        #expect(rows.contains { $0.reason == .inTheLaundry })
        #expect(rows.contains { $0.reason == .turnedDown })

        let extra = try #require(plan.laundryExtra)
        #expect(ScreenshotSwapReasons.extraKinds.contains(extra.category))
        #expect(closet.first { $0.id == extra.id }?.isAvailable == false)
        #expect(!card.outfit.extras.contains { $0.id == extra.id })
        let extraRows = ScreenshotSwapReasons.extrasLeftOut(of: card, in: model, closet: closet, profile: profile)
        #expect(extraRows.contains { row in
            row.reason == .inTheLaundry && row.isTappable && row.version.outfit.extras.contains { $0.id == extra.id }
        })
    }

    @Test func onlyTheArgumentStartsIt() {
        #expect(ScreenshotSwapReasons.isActive(in: ["FitMe", "-FitMeScreenshots", "-FitMeSwapReasons"]))
        #expect(!ScreenshotSwapReasons.isActive(in: ["FitMe", "-FitMeScreenshots"]))
        // Without the screenshot stage there is no demo closet to stage it on, and the normal store stays.
        #expect(!ScreenshotSwapReasons.isActive(in: ["FitMe", "-FitMeSwapReasons"]))
    }

    /// The stage's laundry and turned-down outfit live in a store that ends with the run: a launch without the
    /// argument finds neither.
    @Test func theStageLeavesNothingBehind() throws {
        let staged = try AppEnvironment.makeContainer(arguments: ["FitMe", "-FitMeScreenshots", "-FitMeSwapReasons"])
        let inMemory = staged.configurations.map(\.isStoredInMemoryOnly)
        #expect(!inMemory.isEmpty && !inMemory.contains(false))
    }
}
