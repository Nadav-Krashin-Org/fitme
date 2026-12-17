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
    /// What the closet lacks for the occasion, when that's why the search found nothing (never asked around a piece)
    /// or why it found stand-ins (`ScoredOutfit.standIn`). Set with the outfits it is about.
    private(set) var closetGap: ClosetGap?
    /// The same for the stylist's picks: they come from a search of their own, made when the stylist was asked.
    private(set) var pickedFor: OutfitContext?
    /// Outfits hidden with 👎 this session.
    private(set) var dismissed: Set<String> = []
    /// Outfits swapped into the stylist's picks by hand, shown there though hidden with ✕ elsewhere until the
    /// picks are asked for again. They stay in `dismissed`, which the next search goes by.
    private var swappedIntoPicks: Set<String> = []
    /// The latest confirmation to show, if any.
    var toast: Toast?
    private(set) var weather: WeatherState = .idle
    private(set) var stylist: StylistState = .idle
    private(set) var calendarHints: CalendarState = .unavailable
    /// The event chosen with "Dress for it"; other events may call for the same occasion.
    private var dressedForHintID: String?
    /// Counts searches for suggestions: one that finishes after a newer one started is dropped.
    private var latestRefresh = 0
    /// The stylist request whose picks are on screen (`shownPicks`).
    private(set) var shownPicksRequest = 0
    /// The search whose outfits are on screen. An Undo of ✕ puts its outfit back only into the list it was taken
    /// from: a Formal stand-in hidden before a change to Casual must not come back among the casual outfits. A
    /// detail opened on a card swaps only in the list it was opened on, for the same reason.
    private(set) var shownSearch = 0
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
    ) async -> Suggestions

    /// When set, every suggestion is built around this item ("Outfits with this").
    let anchor: Item?
    let generator: OutfitGenerator
    private let search: Search
    private let weatherService: any WeatherProviding
    private let outfitStylist: any OutfitStylist
    private let calendar: any CalendarReading
    /// The scale the screen shows, read when it's needed: Settings can change it while Today is open.
    let units: TemperatureUnitModel

    /// The day suggestions are for. The engine ranks equal outfits differently from day to day, so a test that
    /// expects one outfit on the list pins the day (one such test passed on 16 December 2026 and failed on the
    /// 17th).
    private let now: () -> Date

    init(
        generator: OutfitGenerator,
        weatherService: any WeatherProviding,
        stylist: any OutfitStylist,
        calendar: any CalendarReading,
        units: TemperatureUnitModel,
        anchor: Item? = nil,
        search: Search? = nil,
        now: @escaping () -> Date = { .now }
    ) {
        self.now = now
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

    func context(profile: StyleProfile? = nil, date: Date? = nil) -> OutfitContext {
        OutfitContext(
            occasion: occasion,
            weather: Weather(
                feelsLikeC: feelsLikeC,
                precipitationChance: isRainy ? Self.rainyChance : 0,
                dayRange: feelsLikeC == forecastNowC ? forecastRange : nil
            ),
            date: date ?? now(),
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
        let result = await search(closet, context, Self.suggestionCount, anchor(in: closet))
        guard refresh == latestRefresh else { return }
        let found = result.outfits
        // The gap the search found, said over stand-ins or on the empty card. An empty "Outfits with this" is the
        // piece's doing, and keeps the general wording.
        let isStandingIn = found.first?.standIn != nil
        let gap = (found.isEmpty && anchor == nil) || isStandingIn ? result.gap : nil
        suggestedFor = context
        closetGap = gap.map { ClosetGap(gap: $0, closet: closet, context: context) }
        shownSearch = refresh
        closetBeingSearched = nil
        // `dismissed` as it is now: an outfit hidden while the search ran isn't in the profile the search used.
        suggestions = found.filter { !dismissed.contains($0.id) }
    }

    /// Whether the suggestions are the closest outfits the closet makes to an occasion it can't dress.
    var showsStandIns: Bool {
        suggestions.first?.standIn != nil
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

    /// The cold note for the current suggestions, at the temperature the person is dressed for. For stand-ins, the
    /// day they were found for, as the occasion they were found as: a run is dressed for warmer than a casual day,
    /// and while a search for another temperature runs, the note stays with the outfits on screen.
    func coldNote(profile: StyleProfile) -> String? {
        let day = suggestions.first.flatMap { $0.standIn == nil ? nil : scoredFor($0) } ?? context(profile: profile)
        return Self.coldNote(for: suggestions, coolestC: day.dressingWeather.coolestC, unit: units.unit)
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
        return picks.filter { !dismissed.contains($0.outfit.id) || swappedIntoPicks.contains($0.outfit.id) }
    }

    // MARK: Reactions

    /// ♥ saves the outfit and teaches the engine you like these pairings; tapping again takes both back. A stand-in
    /// is saved with no occasion: it isn't an outfit for the one asked for, nor was that one chosen.
    func toggleSaved(_ outfit: ScoredOutfit, isSaved: Bool, recorder: FeedbackRecorder) {
        if isSaved {
            recorder.unlike(outfit.outfit)
            toast = Toast(symbol: "heart.slash", message: "Removed from saved")
        } else {
            recorder.like(outfit.outfit, occasion: outfit.standIn == nil ? occasion : nil)
            toast = Toast(symbol: "heart.fill", message: "Saved. You'll see more like this.")
        }
    }

    /// ✕ hides the outfit for good and nudges the engine away from its pairings, with an undo.
    func dismiss(_ outfit: ScoredOutfit, recorder: FeedbackRecorder, now: Date = .now) {
        guard let index = suggestions.firstIndex(of: outfit) else { return }
        let search = shownSearch
        suggestions.remove(at: index)
        dismissed.insert(outfit.id)
        swappedIntoPicks.remove(outfit.id)
        recorder.record(.disliked, for: outfit.outfit, on: now)
        let correctedAt = recorder.profile().correctedAt
        toast = Toast(symbol: "eye.slash", message: "Hidden. FitMe won't suggest it again.") { [weak self] in
            // Undoes this hide only. After a correction on Your style (the outfit brought back, or everything
            // forgotten) there is nothing of it to take back, even if the outfit was hidden again since.
            let profile = recorder.profile()
            guard let self, profile.correctedAt == correctedAt, profile.rejects(outfit.outfit) else { return }
            dismissed.remove(outfit.id)
            // Back into the list it was hidden from, and only that one: after a refresh it is no longer hidden,
            // and stays off the list until a search chooses it. A refresh can have changed the occasion, and it
            // can have filled its place: with another tee over a long sleeve, of which the list shows one, or with
            // its two tops the other way round.
            // Nor when a swap has put it on screen again since.
            let canBeShown = !suggestions.contains {
                $0.id == outfit.id || OutfitGenerator.cannotBeShown(outfit.outfit, beside: $0.outfit)
            }
            if shownSearch == search, canBeShown {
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

    /// "Wear this" logs the outfit as today's, so its pieces rest for a few days; tapping again takes it back. A
    /// stand-in is logged with no occasion: it wasn't worn as the one asked for.
    func toggleWorn(_ outfit: ScoredOutfit, recorder: FeedbackRecorder, now: Date = .now) {
        if let entry = recorder.wearEntry(for: outfit.id, on: now) {
            unwear(entry, recorder: recorder)
            return
        }
        let entry = recorder.wear(outfit.outfit, occasion: outfit.standIn == nil ? occasion : nil, on: now)
        toast = Toast(symbol: "checkmark.circle.fill", message: "Today's outfit. Find it in Saved → Worn.") {
            recorder.undoWear(entry)
        }
    }

    func unwear(_ entry: WearEntry, recorder: FeedbackRecorder) {
        recorder.unwear(entry)
        toast = Toast(symbol: "arrow.uturn.backward", message: "No longer today's outfit")
    }

    // MARK: Swap one piece

    /// Puts a swapped version where the outfit was, in the list its detail was opened on (`list`) if that is still
    /// on screen. A new piece changes only that card: a pick and a suggestion of the same clothes are two choices.
    /// When only the extras changed, every card of the same clothes wears them (the two never disagree), and keeps
    /// its score: a ♥ since then mustn't move its match, and a pick's reason is about the clothes, which are the same.
    /// It keeps the reason its clothes were swapped in anyway for too (`ScoredOutfit.forcedFor`), and takes each new
    /// extra's (`forcedExtras`): an extra swapped in anyway says so on every one of those cards, and one offered
    /// clears it on all of them. A pick with a new piece says it was swapped instead. Whether the version went in.
    @discardableResult
    func replace(_ original: Outfit, with swapped: ScoredOutfit, in list: ShownList) -> Bool {
        guard isShown(original, in: list), keepsAnchor(swapped) else { return false }
        let onlyExtrasChanged = swapped.id == original.id
        if onlyExtrasChanged || list.isSuggestions,
           let index = suggestions.firstIndex(where: { $0.id == original.id }) {
            suggestions[index] = onlyExtrasChanged ? suggestions[index].wearingExtras(of: swapped) : swapped
        }
        if onlyExtrasChanged || !list.isSuggestions, case let .picked(picks) = stylist {
            // A pick of the clothes swapped in, hidden with ✕ (else the version would repeat it), goes: the version
            // takes its place, and the two would be one outfit on two cards.
            let kept = onlyExtrasChanged ? picks : picks.filter { $0.outfit.id != swapped.id }
            stylist = .picked(kept.map { pick in
                guard pick.outfit.id == original.id else { return pick }
                guard !onlyExtrasChanged else {
                    return StylistPick(outfit: pick.outfit.wearingExtras(of: swapped), reason: pick.reason)
                }
                swappedIntoPicks.insert(swapped.id)
                // The stylist's reason was about the clothes it chose, and isn't asked for again.
                return StylistPick(outfit: swapped, reason: "You swapped a piece of the stylist's pick.")
            })
        }
        toast = Toast(symbol: "arrow.triangle.2.circlepath", message: "Swapped")
        return true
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
        let candidates = await search(closet, context, Self.stylistCandidateCount, anchor(in: closet)).outfits
        guard request == latestStylistRequest else { return }
        // Stand-ins are only the closest the closet makes: there is nothing for the occasion to choose from.
        guard !candidates.isEmpty, candidates.first?.standIn == nil else {
            stylist = .failed("Nothing in your closet fits this occasion and weather.")
            return
        }
        do {
            let picks = try await outfitStylist.pick(from: candidates, context: context, unit: units.unit)
            guard request == latestStylistRequest else { return }
            // A pick of clothes already suggested wears the extras that suggestion has now (the user may have
            // changed them), and the reasons any were swapped in anyway for, so the two cards for one outfit never
            // disagree.
            pickedFor = context
            shownPicksRequest = request
            swappedIntoPicks = []
            stylist = .picked(picks.map { pick in
                guard let shown = suggestions.first(where: { $0.id == pick.outfit.id }) else { return pick }
                return StylistPick(outfit: pick.outfit.wearingExtras(of: shown), reason: pick.reason)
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
    ) async -> Suggestions {
        generator.suggestions(from: closet, context: context, limit: limit, mustInclude: anchor)
    }
}
