import FitEngine
import Foundation
import Observation

/// Inputs and results for the "what do I wear today" screen.
@MainActor
@Observable
final class TodayModel {
    enum WeatherState: Equatable {
        case idle
        /// The location was never asked for (or the user said "Not now"): the weather waits for a tap.
        case needsLocation
        /// Location is refused for FitMe. Only the system's Settings can change that, so that is what's offered.
        case locationOff
        case loading
        case loaded(DayForecast)
        case failed(String)
    }

    enum CalendarState: Equatable {
        /// Not read: access was refused, or the screen isn't today's.
        case unavailable
        case notAsked
        case hints([CalendarHint])
    }

    enum StylistState: Equatable {
        case idle
        case loading
        case picked([StylistPick])
        case failed(String)
    }

    static let temperatureRange: ClosedRange<Double> = -10 ... 40
    private nonisolated static let suggestionCount = 5
    /// The stylist chooses from more candidates than are shown, so it can surface outfits the scorer ranked lower.
    private nonisolated static let stylistCandidateCount = 12
    /// Chance of rain to assume when the user says it's raining.
    private static let rainyChance = 0.8

    var occasion: Occasion = .casual
    var feelsLikeC = 20.0
    var isRainy = false
    /// How much color the user is in the mood for; Mixed (judged on merit) by default.
    var palette: Palette = .balanced
    /// The forecast's feels-like now and its range for the rest of the day. The range applies while the slider still
    /// shows the forecast's "now"; a temperature set by hand is dressed for exactly.
    private var forecastNowC: Double?
    private var forecastRange: ClosedRange<Double>?
    private(set) var suggestions: [ScoredOutfit] = []
    /// The day, occasion and taste `suggestions` were found for. Not always what the controls show now: while a
    /// search runs after a change of occasion or temperature the old outfits stay on screen, and one opened then
    /// is explained by what it was suggested for.
    private(set) var suggestedFor: OutfitContext?
    /// The same for the stylist's picks: they come from a search of their own, made when the stylist was asked.
    private(set) var pickedFor: OutfitContext?
    /// Outfits hidden with 👎 this session.
    private(set) var dismissed: Set<String> = []
    /// The latest confirmation to show, if any.
    var toast: Toast?
    private(set) var weather: WeatherState = .idle
    private(set) var stylist: StylistState = .idle
    private(set) var calendarHints: CalendarState = .unavailable
    /// The event chosen with "Dress for it"; other events may call for the same occasion.
    private var dressedForHintID: String?
    /// Counts searches for suggestions: one that finishes after a newer one started is dropped.
    private var latestRefresh = 0
    /// The closet being searched while a search is under way. An Undo of ✕ that lands meanwhile searches again:
    /// the result on its way was worked out with the outfit still hidden.
    private var closetBeingSearched: [Item]?
    /// That second search, so a test can wait for it.
    private(set) var refreshAfterUndo: Task<Void, Never>?
    /// Counts what the stylist was asked. New suggestions make an answer still on its way out of date.
    private var latestStylistRequest = 0

    /// Finds the best `limit` outfits for a closet and a day. The app's runs the generator off the main actor; a
    /// test's can hold a search back to choose which of two finishes first.
    typealias Search = @Sendable (
        _ closet: [Item], _ context: OutfitContext, _ limit: Int, _ anchor: Item?
    ) async -> [ScoredOutfit]

    /// When set, every suggestion is built around this item ("Outfits with this").
    let anchor: Item?
    private let generator: OutfitGenerator
    private let search: Search
    private let weatherService: any WeatherProviding
    private let outfitStylist: any OutfitStylist
    private let calendar: any CalendarReading
    /// The scale the screen shows, read when it's needed: Settings can change it while Today is open.
    let units: TemperatureUnitModel

    init(
        generator: OutfitGenerator,
        weatherService: any WeatherProviding,
        stylist: any OutfitStylist,
        calendar: any CalendarReading,
        units: TemperatureUnitModel,
        anchor: Item? = nil,
        search: Search? = nil
    ) {
        self.anchor = anchor
        self.generator = generator
        self.search = search ?? { closet, context, limit, anchor in
            await Self.suggest(generator: generator, closet: closet, context: context, limit: limit, anchor: anchor)
        }
        self.weatherService = weatherService
        outfitStylist = stylist
        self.calendar = calendar
        self.units = units
    }

    func context(profile: StyleProfile? = nil, date: Date = .now) -> OutfitContext {
        OutfitContext(
            occasion: occasion,
            weather: Weather(
                feelsLikeC: feelsLikeC,
                precipitationChance: isRainy ? Self.rainyChance : 0,
                dayRange: feelsLikeC == forecastNowC ? forecastRange : nil
            ),
            date: date,
            profile: profile,
            palette: palette
        )
    }

    /// The weather FitMe really has, for the stylist chat: nil unless a forecast is loaded. The slider's 20° is a
    /// starting point, not weather, and one set by hand is for today's suggestions.
    var knownWeather: Weather? {
        guard case let .loaded(forecast) = weather else { return nil }
        return Weather(
            feelsLikeC: forecast.feelsLikeNowC,
            precipitationChance: forecast.precipitationChance,
            dayRange: Self.dayRange(of: forecast)
        )
    }

    // MARK: Suggestions

    func refresh(closet: [Item], profile: StyleProfile) async {
        latestRefresh += 1
        let refresh = latestRefresh
        // The stylist's picks, or an answer still on its way, were about the suggestions being replaced.
        latestStylistRequest += 1
        stylist = .idle
        closetBeingSearched = closet
        let context = context(profile: profile)
        let found = await search(closet, context, Self.suggestionCount, anchor(in: closet))
        guard refresh == latestRefresh else { return }
        suggestedFor = context
        closetBeingSearched = nil
        // `dismissed` as it is now: an outfit hidden while the search ran isn't in the profile the search used.
        suggestions = found.filter { !dismissed.contains($0.id) }
    }

    /// Whether the outfit (by its clothes) is on this screen now, as a suggestion or a stylist pick: where a swap
    /// made in its detail would land.
    func isSuggested(_ outfit: Outfit) -> Bool {
        suggestions.contains { $0.id == outfit.id } || stylistPicks.contains { $0.outfit.id == outfit.id }
    }

    /// The item this screen builds outfits around, as the closet has it now: it may have been edited, or sent to
    /// the laundry, since the screen opened. One deleted since is searched for as it was.
    private func anchor(in closet: [Item]) -> Item? {
        anchor.map { held in closet.first { $0 == held } ?? held }
    }

    /// Stops hiding the outfits the profile no longer rejects: ones brought back on Your style, or all of them after
    /// "Forget what FitMe learned". `rejected` is the profile's list as it is now.
    func forgetDismissals(notIn rejected: Set<String>) {
        dismissed.formIntersection(rejected)
    }

    /// The cold note for the current suggestions, at the temperature the person is dressed for.
    func coldNote(profile: StyleProfile) -> String? {
        let coolestC = context(profile: profile).dressingWeather.coolestC
        return Self.coldNote(for: suggestions, coolestC: coolestC, unit: units.unit)
    }

    /// What the stylist section shows: with every pick hidden by ✕, the offer to ask again.
    var stylistDisplay: StylistState {
        if case .picked = stylist, stylistPicks.isEmpty {
            return .idle
        }
        return stylist
    }

    /// The stylist's picks, less any outfit hidden with ✕ since (also while the stylist was still answering).
    var stylistPicks: [StylistPick] {
        guard case let .picked(picks) = stylist else { return [] }
        return picks.filter { !dismissed.contains($0.outfit.id) }
    }

    // MARK: Reactions

    /// ♥ saves the outfit and teaches the engine you like these pairings; tapping again takes both back.
    func toggleSaved(_ outfit: ScoredOutfit, isSaved: Bool, recorder: FeedbackRecorder) {
        if isSaved {
            recorder.unlike(outfit.outfit)
            toast = Toast(symbol: "heart.slash", message: "Removed from saved")
        } else {
            recorder.like(outfit.outfit, occasion: occasion)
            toast = Toast(symbol: "heart.fill", message: "Saved. You'll see more like this.")
        }
    }

    /// ✕ hides the outfit for good and nudges the engine away from its pairings, with an undo.
    func dismiss(_ outfit: ScoredOutfit, recorder: FeedbackRecorder, now: Date = .now) {
        guard let index = suggestions.firstIndex(of: outfit) else { return }
        suggestions.remove(at: index)
        dismissed.insert(outfit.id)
        recorder.record(.disliked, for: outfit.outfit, on: now)
        let correctedAt = recorder.profile().correctedAt
        toast = Toast(symbol: "eye.slash", message: "Hidden. FitMe won't suggest it again.") { [weak self] in
            // Undoes this hide only. After a correction on Your style (the outfit brought back, or everything
            // forgotten) there is nothing of it to take back, even if the outfit was hidden again since.
            let profile = recorder.profile()
            guard let self, profile.correctedAt == correctedAt, profile.rejects(outfit.outfit) else { return }
            dismissed.remove(outfit.id)
            // A refresh since the hide may have filled its place: with another tee over a long sleeve, of which
            // the list shows one, or with its two tops the other way round. Then it is no longer hidden, and
            // stays off this list until a search chooses it.
            let canBeShown = !suggestions.contains { OutfitGenerator.cannotBeShown(outfit.outfit, beside: $0.outfit) }
            if canBeShown {
                suggestions.insert(outfit, at: min(index, suggestions.count))
            }
            recorder.revert(.disliked, for: outfit.outfit, recordedOn: now)
            if let closet = closetBeingSearched {
                // Counted now, not when the new search starts: the one under way may come back first, and must
                // not be shown in between.
                latestRefresh += 1
                refreshAfterUndo = Task { await self.refresh(closet: closet, profile: recorder.profile()) }
            }
        }
    }

    /// "Wear this" logs the outfit as today's, so its pieces rest for a few days; tapping again takes it back.
    func toggleWorn(_ outfit: ScoredOutfit, recorder: FeedbackRecorder, now: Date = .now) {
        if let entry = recorder.wearEntry(for: outfit.id, on: now) {
            unwear(entry, recorder: recorder)
            return
        }
        let entry = recorder.wear(outfit.outfit, occasion: occasion, on: now)
        toast = Toast(symbol: "checkmark.circle.fill", message: "Today's outfit. Find it in Saved → Worn.") {
            recorder.undoWear(entry)
        }
    }

    func unwear(_ entry: WearEntry, recorder: FeedbackRecorder) {
        recorder.unwear(entry)
        toast = Toast(symbol: "arrow.uturn.backward", message: "No longer today's outfit")
    }

    // MARK: Swap one piece

    /// Puts a swapped version where the suggestion was. When only the extras changed, the card keeps its score (a ♥
    /// since then mustn't move its match), and a stylist pick of the same clothes changes with it: its reason is
    /// about the clothes, which are the same.
    func replace(_ original: Outfit, with swapped: ScoredOutfit) {
        let onlyExtrasChanged = swapped.id == original.id
        let index = suggestions.firstIndex { $0.id == original.id }
        if let index {
            suggestions[index] = onlyExtrasChanged ? suggestions[index].wearing(swapped.outfit) : swapped
        }
        var isPickEdited = false
        if onlyExtrasChanged, case let .picked(picks) = stylist {
            isPickEdited = picks.contains { $0.outfit.id == original.id }
            stylist = .picked(picks.map { pick in
                pick.outfit.id == original.id
                    ? StylistPick(outfit: pick.outfit.wearing(swapped.outfit), reason: pick.reason) : pick
            })
        }
        guard index != nil || isPickEdited else { return }
        toast = Toast(symbol: "arrow.triangle.2.circlepath", message: "Swapped")
    }

    // MARK: Weather

    /// Fills temperature and rain from the forecast for the user's location. Manual edits still win afterwards.
    /// What Today does by itself when it opens: gets the weather if it may, and never brings up the system's
    /// location question. That is asked on a tap (onboarding's "Use my location", or the weather card's).
    func loadWeatherIfAllowed() async {
        guard weatherService.locationAccess != .notAsked else {
            weather = .needsLocation
            return
        }
        await loadWeather()
    }

    /// The app is in front again. If the weather was waiting on the location and it has since been allowed (in
    /// Settings, where "Open Settings" leads), get it; otherwise leave the card as it is, without asking.
    func locationAccessMayHaveChanged() async {
        guard weather == .locationOff || weather == .needsLocation, weatherService.locationAccess == .granted
        else { return }
        await loadWeather()
    }

    func loadWeather() async {
        weather = .loading
        do {
            let forecast = try await weatherService.forecastHere()
            weather = .loaded(forecast)
            resetToForecast()
        } catch WeatherError.locationDenied {
            weather = .locationOff
        } catch {
            weather = .failed((error as? WeatherError)?.userMessage ?? WeatherError.unavailable.userMessage)
        }
    }

    /// Sets the temperature and rain to the loaded forecast's, as when it arrived: also "Use today's weather", after
    /// either was changed by hand. The day's range applies again with it. Without a forecast there is nothing to go
    /// back to, and what was set stays.
    func resetToForecast() {
        guard case let .loaded(forecast) = weather else { return }
        feelsLikeC = Self.feelsLike(in: forecast)
        forecastNowC = feelsLikeC
        forecastRange = Self.dayRange(of: forecast)
        isRainy = Self.isRainy(in: forecast)
    }

    // MARK: Calendar

    /// Reads the rest of today's events for ones worth dressing for. Never prompts; `connectCalendar` does.
    func loadCalendarHints(now: Date = .now, calendar dates: Calendar = .current) async {
        switch calendar.access {
        case .notAsked:
            calendarHints = .notAsked
        case .denied:
            calendarHints = .unavailable
        case .granted:
            let endOfDay = dates.date(byAdding: .day, value: 1, to: dates.startOfDay(for: now)) ?? now
            calendarHints = await .hints(OccasionHint.hints(from: calendar.events(from: now, to: endOfDay)))
        }
    }

    func connectCalendar(now: Date = .now) async {
        _ = await calendar.requestAccess()
        await loadCalendarHints(now: now)
    }

    /// Switches the occasion to what an event calls for.
    func dress(for hint: CalendarHint) {
        dressedForHintID = hint.id
        occasion = hint.occasion
        toast = Toast(symbol: "calendar", message: "Dressing for \(hint.title)")
    }

    /// True for the event last dressed for, while its occasion is still the one chosen.
    func isDressing(for hint: CalendarHint) -> Bool {
        dressedForHintID == hint.id && occasion == hint.occasion
    }

    // MARK: Stylist

    func askStylist(closet: [Item], profile: StyleProfile) async {
        latestStylistRequest += 1
        let request = latestStylistRequest
        stylist = .loading
        let context = context(profile: profile)
        let candidates = await search(closet, context, Self.stylistCandidateCount, anchor(in: closet))
        guard request == latestStylistRequest else { return }
        guard !candidates.isEmpty else {
            stylist = .failed("Nothing in your closet fits this occasion and weather.")
            return
        }
        do {
            let picks = try await outfitStylist.pick(from: candidates, context: context, unit: units.unit)
            guard request == latestStylistRequest else { return }
            // A pick of clothes already suggested wears the extras that suggestion has now (the user may have
            // changed them), so the two cards for one outfit never disagree.
            pickedFor = context
            stylist = .picked(picks.map { pick in
                guard let shown = suggestions.first(where: { $0.id == pick.outfit.id }) else { return pick }
                return StylistPick(outfit: pick.outfit.wearing(shown.outfit), reason: pick.reason)
            })
        } catch {
            guard request == latestStylistRequest else { return }
            stylist = .failed((error as? ClaudeError)?.userMessage ?? "The stylist couldn't answer. Try again.")
        }
    }

    /// Runs off the main actor: outfit search over a full closet takes long enough to drop frames.
    @concurrent
    private nonisolated static func suggest(
        generator: OutfitGenerator,
        closet: [Item],
        context: OutfitContext,
        limit: Int,
        anchor: Item?
    ) async -> [ScoredOutfit] {
        generator.suggest(from: closet, context: context, limit: limit, mustInclude: anchor)
    }
}

extension TodayModel {
    /// Versions of an outfit with one piece changed, for today's occasion and weather. On "Outfits with this" they
    /// are judged as the outfit was, so one whose layer got a jacket over it can still change its shoes.
    ///
    /// `scoredFor` is the day the outfit was suggested for, when its detail holds one: the versions are scored
    /// for that day, not for controls changed since, so the detail explains them by what they were scored with.
    ///
    /// A version takes the outfit's place in the list, so it is offered beside the other suggestions there now:
    /// one that would be a second tee over a long sleeve on the screen isn't (`OutfitGenerator.cannotBeShown`).
    func swaps(
        replacing piece: Item,
        in outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil
    ) -> [ScoredOutfit] {
        generator.swaps(
            replacing: piece,
            in: outfit,
            from: closet,
            context: scoredFor ?? context(profile: profile),
            builtAround: anchor,
            coldCause: coldCause(of: outfit),
            beside: suggestions.map(\.outfit).filter { $0.id != outfit.id }
        )
    }

    /// Versions of an outfit with an extra of a kind it goes without, for today's occasion and weather.
    func additions(
        of kind: ItemCategory,
        to outfit: Outfit,
        closet: [Item],
        profile: StyleProfile,
        scoredFor: OutfitContext? = nil
    ) -> [ScoredOutfit] {
        let context = scoredFor ?? context(profile: profile)
        return generator.additions(
            of: kind,
            to: outfit,
            from: closet,
            context: context,
            coldCause: coldCause(of: outfit)
        )
    }

    /// Why the suggestion in these clothes is shown though it's too cold for the day, if it is: a version of it with
    /// another bag is too cold for the same reason.
    private func coldCause(of outfit: Outfit) -> ColdCause? {
        suggestions.first { $0.id == outfit.id }?.coldCause
    }
}
