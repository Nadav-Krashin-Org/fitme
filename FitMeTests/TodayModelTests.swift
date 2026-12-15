import FitEngine
import Foundation
import SwiftData
import Testing
@testable import FitMe

@MainActor
struct TodayModelTests {
    let closet = try! DemoCloset.items()
    let container = try! Persistence.makeInMemoryContainer()

    @Test func suggestsValidOutfitsForTheChosenOccasion() async {
        let model = makeTodayModel()
        model.occasion = .formal

        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(!model.suggestions.isEmpty)
        #expect(model.suggestions.count <= 5)
        for suggestion in model.suggestions {
            #expect(Rules.isValid(suggestion.outfit, context: model.context()))
        }
    }

    @Test func withoutSuggestionsItSaysWhatTheClosetIsMissing() {
        let noShoes = closet.filter { $0.category != .shoes }
        #expect(TodayModel.noSuggestionsMessage(closet: noShoes)
            == "Add shoes to see your first outfit. An outfit is a top and bottoms, or a one-piece, with shoes.")
        // A dress needs only shoes, and the sentence about what an outfit is must not say otherwise.
        let dress = Item(id: "d", name: "Dress", category: .onePiece, colors: [], formality: 3, warmth: 2)
        #expect(TodayModel.noSuggestionsMessage(closet: [dress])
            == "Add shoes to see your first outfit. An outfit is a top and bottoms, or a one-piece, with shoes.")
        let onlyShoes = closet.filter { $0.category == .shoes }
        #expect(TodayModel.noSuggestionsMessage(closet: onlyShoes)
            == "Add tops and bottoms to see your first outfit. An outfit is a top and bottoms, or a one-piece, "
            + "with shoes.")
        #expect(TodayModel.noSuggestionsMessage(closet: closet)
            == "Nothing in your closet suits this occasion and weather yet.")
    }

    /// Today's settings are one line until changed, so the first outfit is on screen when Today opens.
    @Test func theConditionsAreSummedUpInOneLine() {
        #expect(TodayConditionsCard.summary(feelsLikeC: 18.4, isRainy: false, palette: .balanced, unit: .celsius)
            == "Dressing for 18° · mixed colors")
        #expect(TodayConditionsCard.summary(feelsLikeC: -3, isRainy: true, palette: .neutral, unit: .celsius)
            == "Dressing for -3° · rain · neutral colors")
    }

    @Test func whenNothingIsWarmEnoughItSaysACoatIsMissing() {
        let outfit = Outfit(items: Array(closet.prefix(1)))
        let breakdown = OutfitScorer().score(outfit, context: makeTodayModel().context())
        let tooCold = ScoredOutfit(outfit: outfit, breakdown: breakdown, isWarmEnough: false)
        let warm = ScoredOutfit(outfit: outfit, breakdown: breakdown)

        let note = "Nothing in your closet is warm enough for -5°. A winter coat would cover it; "
            + "these are the warmest you have."
        #expect(TodayModel.coldNote(for: [tooCold], coolestC: -4.6, unit: .celsius) == note)
        #expect(TodayModel.coldNote(for: [warm], coolestC: -4.6, unit: .celsius) == nil)
        #expect(TodayModel.coldNote(for: [], coolestC: -4.6, unit: .celsius) == nil)
    }

    /// The cold note names the temperature the person is dressed for (Codex review, 2026-12-03: it named the
    /// forecast, so someone who feels the cold read "nothing is warm enough for 9°" while dressed for 3°).
    @Test func theColdNoteUsesTheTemperatureSetting() async {
        let layers: Set<ItemCategory> = [.outerwear, .midLayer]
        let noLayers = closet.filter { !layers.contains($0.category) }
        let model = makeTodayModel()
        model.feelsLikeC = 9
        let feelsTheCold = StyleProfile(temperatureFeel: .runsVeryCold)

        await model.refresh(closet: noLayers, profile: feelsTheCold)

        #expect(model.coldNote(profile: feelsTheCold)?.contains("warm enough for 3°") == true)
    }

    /// ✕ on a suggestion the stylist also picked hides the stylist's card too; undo brings both back (Codex review,
    /// 2026-12-03).
    @Test func dismissingASuggestionHidesItsStylistPick() async throws {
        let model = makeTodayModel(stylist: FakeStylist(picksBest: true))
        let recorder = FeedbackRecorder(context: container.mainContext)
        await model.refresh(closet: closet, profile: StyleProfile())
        await model.askStylist(closet: closet, profile: StyleProfile())
        let outfit = try #require(model.suggestions.first)
        #expect(model.stylistPicks.map(\.outfit) == [outfit])

        model.dismiss(outfit, recorder: recorder)
        #expect(model.stylistPicks.isEmpty)
        #expect(model.stylistDisplay == .idle, "with every pick hidden, offer to ask again")

        let undo = try #require(model.toast?.undo)
        undo()
        #expect(model.stylistPicks.map(\.outfit) == [outfit])
        #expect(model.stylistDisplay == model.stylist)
    }

    @Test func emptyClosetGivesNoSuggestions() async {
        let model = makeTodayModel()
        await model.refresh(closet: [], profile: StyleProfile())
        #expect(model.suggestions.isEmpty)
    }

    @Test func anchoredSuggestionsAllIncludeTheItem() async throws {
        let sweater = try #require(closet.first { $0.id == "t13" })
        let model = makeTodayModel(anchor: sweater)
        model.feelsLikeC = 12

        await model.refresh(closet: closet, profile: StyleProfile())

        #expect(!model.suggestions.isEmpty)
        #expect(model.suggestions.allSatisfy { $0.outfit.contains(sweater) })
    }

    private func modelWithSuggestions() async throws -> (TodayModel, FeedbackRecorder) {
        let model = makeTodayModel()
        await model.refresh(closet: closet, profile: StyleProfile())
        try #require(model.suggestions.count >= 2)
        return (model, FeedbackRecorder(context: container.mainContext))
    }

    /// Regression: liking an outfit used to overwrite "worn", so "Wear this" came back.
    @Test func savingKeepsTheOutfitWorn() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[0]

        model.toggleWorn(outfit, recorder: recorder)
        model.toggleSaved(outfit, isSaved: false, recorder: recorder)

        #expect(recorder.wearEntry(for: outfit.id) != nil)
    }

    /// ✕ used to hide an outfit only until the app restarted; the stored profile now keeps it out.
    @Test func aDismissedOutfitStaysHiddenAfterARestart() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[1]
        model.dismiss(outfit, recorder: recorder)

        let relaunched = makeTodayModel()
        await relaunched.refresh(closet: closet, profile: recorder.profile())

        #expect(!relaunched.suggestions.contains { $0.id == outfit.id })
    }

    @Test func dismissingHidesWithAnUndoThatRestoresIt() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[1]

        model.dismiss(outfit, recorder: recorder)

        #expect(!model.suggestions.contains(outfit))
        #expect(recorder.profile().affinityScore(outfit.outfit.items, on: .now) < 0.5)
        let undo = try #require(model.toast?.undo, "dismissing offers an undo")

        undo()

        #expect(model.suggestions[1] == outfit, "back in its old place")
        #expect(recorder.profile().affinityScore(outfit.outfit.items, on: .now) == 0.5)
        await model.refresh(closet: closet, profile: recorder.profile())
        #expect(model.suggestions.contains(outfit), "no longer hidden after undo")
    }

    @Test func savingStoresTheOutfitAndUnsavingRemovesIt() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[0]

        model.toggleSaved(outfit, isSaved: false, recorder: recorder)
        let saved = try container.mainContext.fetch(FetchDescriptor<SavedOutfit>())
        #expect(saved.map(\.outfitID) == [outfit.id])
        #expect(saved.first?.occasion == model.occasion)
        #expect(model.toast?.message.hasPrefix("Saved") == true)
        #expect(recorder.profile().affinityScore(outfit.outfit.items, on: .now) > 0.5)

        model.toggleSaved(outfit, isSaved: true, recorder: recorder)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<SavedOutfit>()) == 0)
        #expect(recorder.profile().affinityScore(outfit.outfit.items, on: .now) == 0.5)
    }

    /// "Wear this" logs today's outfit; tapping it again takes the wear back, as the Undo does.
    @Test func wearingAgainTakesItBack() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[0]
        for item in outfit.outfit.items {
            container.mainContext.insert(ItemRecord(item: item))
        }

        model.toggleWorn(outfit, recorder: recorder)
        var records = try container.mainContext.fetch(FetchDescriptor<ItemRecord>())
        #expect(records.allSatisfy { $0.wearCount == 1 && $0.lastWorn != nil })
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WearEntry>()) == 1)

        model.toggleWorn(outfit, recorder: recorder)
        records = try container.mainContext.fetch(FetchDescriptor<ItemRecord>())
        #expect(records.allSatisfy { $0.wearCount == 0 && $0.lastWorn == nil })
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WearEntry>()) == 0)
        #expect(recorder.profile().isEmpty)
    }

    @Test func wearingOffersAnUndo() async throws {
        let (model, recorder) = try await modelWithSuggestions()
        let outfit = model.suggestions[0]

        model.toggleWorn(outfit, recorder: recorder)
        let undo = try #require(model.toast?.undo)
        undo()

        #expect(recorder.wearEntry(for: outfit.id) == nil)
    }

    /// "Swap" in an outfit's pieces replaces the suggestion where it was, so the list doesn't jump.
    @Test func aSwapReplacesTheSuggestionInPlace() async throws {
        let (model, _) = try await modelWithSuggestions()
        let original = model.suggestions[1]
        let shoes = try #require(original.outfit.shoes)
        let swapped = try #require(
            model.swaps(replacing: shoes, in: original.outfit, closet: closet, profile: StyleProfile()).first
        )

        model.replace(original.outfit, with: swapped, in: model.shownSuggestions)

        #expect(model.suggestions[1] == swapped)
        #expect(model.suggestions[1].outfit.shoes != shoes)
        #expect(model.toast?.message == "Swapped")
    }

    @Test func weatherFillsTemperatureAndRain() async {
        let model = makeTodayModel()
        await model.loadWeather()

        #expect(model.feelsLikeC == 9)
        #expect(model.isRainy)
        guard case .loaded = model.weather else {
            Issue.record("expected loaded weather, got \(model.weather)")
            return
        }
    }

    /// The chat is told the weather only when FitMe has a forecast, as the forecast says, whatever the slider shows.
    @Test func theWeatherKnownIsTheForecasts() async {
        let model = makeTodayModel()
        #expect(model.knownWeather == nil)
        await model.loadWeather()
        model.feelsLikeC = 25
        #expect(model.knownWeather == Weather(feelsLikeC: 8.6, precipitationChance: 0.7, dayRange: 5 ... 12))
        let failing = makeTodayModel(weather: FakeWeather(result: .failure(.unavailable)))
        await failing.loadWeather()
        #expect(failing.knownWeather == nil)
    }

    /// The forecast's range for the rest of the day reaches the engine, until the user sets a temperature by hand.
    @Test func theDaysRangeHoldsUntilTheSliderMoves() async {
        let model = makeTodayModel()
        await model.loadWeather()
        #expect(model.context().weather.dayRange == 5 ... 12)

        model.feelsLikeC = 15
        #expect(model.context().weather.dayRange == nil)
    }

    /// "Not now" on the weather step means not now: opening Today doesn't bring up the system's location question.
    /// The card offers it, and a tap asks.
    @Test func todayNeverAsksForLocationByItself() async {
        let weather = FakeWeather(locationAccess: .notAsked)
        let model = makeTodayModel(weather: weather)

        await model.loadWeatherIfAllowed()
        #expect(model.weather == .needsLocation)
        #expect(weather.requests.total == 0)

        await model.loadWeather()
        #expect(weather.requests.total == 1)
        guard case .loaded = model.weather else {
            Issue.record("expected loaded weather, got \(model.weather)")
            return
        }
    }

    @Test func todayGetsTheWeatherByItselfOnceLocationIsAllowed() async {
        let allowed = FakeWeather()
        let model = makeTodayModel(weather: allowed)
        await model.loadWeatherIfAllowed()
        #expect(allowed.requests.total == 1)
        #expect(model.feelsLikeC == 9)

        // Refused in the system's settings: no question comes up, and the card says why there is no weather.
        let refused = FakeWeather(result: .failure(.locationDenied), locationAccess: .denied)
        let other = makeTodayModel(weather: refused)
        await other.loadWeatherIfAllowed()
        #expect(other.weather == .locationOff)
    }

    /// "Open Settings" leads out of the app. Back in it with location turned on, the weather comes by itself; with
    /// it still off, nothing is asked and the card stays as it was.
    @Test func comingBackFromSettingsWithLocationOnGetsTheWeather() async {
        let weather = FakeWeather(result: .failure(.locationDenied), locationAccess: .denied)
        let model = makeTodayModel(weather: weather)
        await model.loadWeatherIfAllowed()
        #expect(model.weather == .locationOff)

        await model.locationAccessMayHaveChanged()
        #expect(model.weather == .locationOff)
        #expect(weather.requests.total == 1, "still refused: not tried again")

        weather.access.value = .granted
        await model.locationAccessMayHaveChanged()
        #expect(weather.requests.total == 2)
    }

    @Test func weatherFailureKeepsManualValues() async {
        let model = makeTodayModel(weather: FakeWeather(result: .failure(.locationDenied)))
        model.feelsLikeC = 25

        await model.loadWeather()

        #expect(model.feelsLikeC == 25)
        #expect(model.weather == .locationOff, "refused: the card offers Settings, not another try")
    }

    @Test func stylistPicksComeFromTheCandidates() async throws {
        let model = makeTodayModel()
        await model.askStylist(closet: closet, profile: StyleProfile())

        guard case let .picked(picks) = model.stylist else {
            Issue.record("expected picks, got \(model.stylist)")
            return
        }
        let pick = try #require(picks.first)
        #expect(Rules.isValid(pick.outfit.outfit, context: model.context()))
    }

    @Test func stylistErrorsAreExplained() async {
        let model = makeTodayModel(stylist: FakeStylist(error: ClaudeError.missingAPIKey))
        await model.askStylist(closet: closet, profile: StyleProfile())
        #expect(model.stylist == .failed(ClaudeError.missingAPIKey.userMessage))
    }

    @Test func rainToggleRaisesChanceOfRain() {
        let model = makeTodayModel()
        model.isRainy = true
        #expect(model.context().weather.isRainy)
    }

    @Test func colorMoodReachesTheEngine() {
        let model = makeTodayModel()
        #expect(model.context().palette == .balanced)
        model.palette = .neutral
        #expect(model.context().palette == .neutral)
    }
}
