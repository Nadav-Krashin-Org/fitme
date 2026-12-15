import FitEngine
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    @State private var model: TodayModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    OutfitPlanner(model: model, isToday: true)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Today")
            // On the chat button's row: a row of its own left an empty band above the title.
            .toolbarTitleDisplayMode(.inlineLarge)
            .editorialCanvas()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ChatView(weather: model?.knownWeather)
                    } label: {
                        Label("Stylist chat", systemImage: "bubble.left.and.bubble.right")
                    }
                }
            }
        }
        .task {
            if model == nil {
                model = dependencies.makeTodayModel(anchor: nil, units: temperatureUnit)
            }
        }
    }
}

/// Plans (weather, occasion), suggestions with reactions, and the optional stylist. Shared by Today and
/// "Outfits with this item".
struct OutfitPlanner: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(OnboardingModel.self) private var onboarding
    @Environment(AppNavigation.self) private var navigation
    @Environment(AIConsentModel.self) private var consent
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var model: TodayModel
    /// Today's screen also points to the trip in progress (whose outfits come from the bag) and reads the calendar.
    var isToday = false
    @Query(sort: \ItemRecord.addedAt) private var records: [ItemRecord]
    @Query(sort: \TripRecord.startDate) private var trips: [TripRecord]
    @Query private var profiles: [StyleProfileRecord]
    @Query private var savedOutfits: [SavedOutfit]
    @Query(sort: \WearEntry.wornOn, order: .reverse) private var wears: [WearEntry]
    @State private var selection: OutfitSelection?
    @State private var isShowingGuide = false

    private var closet: [Item] {
        records.map(\.item)
    }

    private var profile: StyleProfile {
        profiles.first?.profile ?? StyleProfile()
    }

    private var wornToday: [WearEntry] {
        wears.filter { Calendar.current.isDateInToday($0.wornOn) }
    }

    var body: some View {
        let recordsByID = Dictionary(uniqueKeysWithValues: records.map { ($0.itemID, $0) })
        let image: (String) -> Data? = { recordsByID[$0]?.cutout }
        let savedIDs = Set(savedOutfits.map(\.outfitID))

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)

                if isToday, let trip = trips.first(where: { $0.details.phase() == .ongoing }) {
                    TripInProgressCard(trip: trip)
                }
                if isToday, !wornToday.isEmpty {
                    wornTodayCard(recordsByID: recordsByID)
                }
                if closet.isEmpty {
                    // Nothing to dress yet, so nothing about the weather: just the way to add clothes.
                    StartClosetCard(wardrobe: Wardrobe(chosen: profile.preferences.wardrobe))
                } else {
                    WeatherCard(state: model.weather, unit: model.units.unit) { Task { await model.loadWeather() } }
                    // Events to dress for come first. The invitation to connect the calendar waits below the
                    // suggestions: a new user should meet an outfit before another question.
                    if isToday, model.calendarHints != .notAsked {
                        CalendarHintsCard(model: model)
                    }
                    occasionChips
                    TodayConditionsCard(model: model, feel: profile.temperatureFeel)
                    SectionTitle(text: "Suggestions")
                }
                if closet.isEmpty {
                    EmptyView()
                } else if model.suggestions.isEmpty {
                    emptyCard(
                        TodayModel.noSuggestionsMessage(closet: closet),
                        offersAdding: TodayModel.needsMoreClothes(closet)
                    )
                } else {
                    if let note = model.coldNote(profile: profile) {
                        Label(note, systemImage: "thermometer.snowflake")
                            .font(.callout)
                            .foregroundStyle(Theme.terracotta)
                            .card()
                    }
                    ForEach(model.suggestions) { suggestion in
                        card(for: suggestion, image: image, isSaved: savedIDs.contains(suggestion.id))
                            .transition(.asymmetric(
                                insertion: .opacity,
                                removal: .scale(scale: 0.9).combined(with: .opacity)
                            ))
                    }
                }

                if !closet.isEmpty {
                    if isToday, model.calendarHints == .notAsked {
                        CalendarHintsCard(model: model)
                    }
                    stylistSection(image: image, savedIDs: savedIDs)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 80)
            .animation(.spring(duration: 0.4), value: model.suggestions)
        }
        .toast(model.toast) { model.toast = nil }
        .sheet(item: $selection) {
            OutfitDetailView(outfit: $0.outfit, occasion: $0.occasion, context: $0.context, swapping: $0.swapping)
        }
        .sheet(isPresented: $isShowingGuide) {
            DressCodeGuideView()
        }
        // After onboarding, which asks for location when its reason is on screen.
        .task(id: onboarding.isDone) {
            if onboarding.isDone, model.weather == .idle {
                await model.loadWeatherIfAllowed()
            }
        }
        .task(id: onboarding.isDone) {
            if onboarding.isDone, isToday {
                await model.loadCalendarHints()
            }
        }
        // Back from Settings, where location may just have been turned on.
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                Task { await model.locationAccessMayHaveChanged() }
            }
        }
        .task(id: TodayRefreshKey(model: model, closet: closet, profile: profile)) {
            await model.refresh(closet: closet, profile: profile)
        }
        // After a correction on Your style (which also re-runs the suggestions, by the key above), an outfit brought
        // back is no longer hidden here either. A ✕ or its Undo isn't a correction: the list stays put.
        .onChange(of: profile.correctedAt) {
            model.forgetDismissals(notIn: profile.rejectedOutfitIDs)
        }
    }

    // MARK: Plans

    /// The chips run to the screen's leading edge; the guide's button stays put at the trailing one, outside the
    /// scroller, so it can't scroll out of reach.
    private var occasionChips: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Occasion.allCases, id: \.self) { occasion in
                        ChipButton(
                            title: occasion.title,
                            isOn: model.occasion == occasion,
                            tint: Theme.tint(for: occasion)
                        ) {
                            model.occasion = occasion
                        }
                    }
                }
                .padding(.leading, Theme.gutter)
                .padding(.trailing, 8)
            }
            CircleIconButton(symbol: "info.circle", label: "About occasions and dress codes") {
                isShowingGuide = true
            }
        }
        .padding(.leading, -Theme.gutter)
    }

    // MARK: Suggestions

    private func card(
        for outfit: ScoredOutfit,
        image: @escaping (String) -> Data?,
        isSaved: Bool,
        reason: String? = nil
    ) -> some View {
        let recorder = FeedbackRecorder(context: modelContext)
        let worn = wornToday.first { $0.outfitID == outfit.id }
        return OutfitCard(
            outfit: outfit,
            image: image,
            reason: reason,
            // Not on a stylist's pick: its line there is the stylist's reason.
            tasteNote: reason == nil
                ? StyleSummary.fitNote(for: outfit.breakdown, leaning: profile.preferences.fit) : nil,
            layerNote: StyleSummary.layerNote(for: outfit.outfit, isWarmEnough: outfit.isWarmEnough),
            isSaved: isSaved,
            wornToday: worn,
            onToggleSave: { model.toggleSaved(outfit, isSaved: isSaved, recorder: recorder) },
            onDismiss: reason == nil ? { model.dismiss(outfit, recorder: recorder) } : nil,
            // The wear the card shows, and asked about if it has a photo: the same outfit may be logged twice in a
            // day (here and in a trip), and looking it up again could take back the other one.
            onWear: {
                if let worn {
                    model.unwear(worn, recorder: recorder)
                } else {
                    model.toggleWorn(outfit, recorder: recorder)
                }
            },
            onOpen: {
                // What this card's outfit was scored for: the stylist's picks come from a search of their own.
                let scoredFor = reason == nil ? model.suggestedFor : model.pickedFor
                selection = OutfitSelection(
                    outfit: outfit.outfit,
                    occasion: scoredFor?.occasion ?? model.occasion,
                    context: scoredFor,
                    swapping: swapping(scoredFor: scoredFor)
                )
            },
            openLabel: "See pieces or swap one"
        )
    }

    /// Swaps on Today come from the whole closet and replace the suggestion in place. They are scored for the day
    /// the outfit was (`scoredFor`), which the open detail explains them by, whatever the controls say by then.
    private func swapping(scoredFor: OutfitContext?) -> OutfitDetailView.Swapping {
        .init(
            options: { piece, outfit in
                model.swaps(replacing: piece, in: outfit, closet: closet, profile: profile, scoredFor: scoredFor)
            },
            additions: { kind, outfit in
                model.additions(of: kind, to: outfit, closet: closet, profile: profile, scoredFor: scoredFor)
            },
            apply: { from, swapped in model.replace(from, with: swapped) },
            isCurrent: { model.isSuggested($0) }
        )
    }

    /// What's logged as worn today, with a way to take it back. Earlier days are in Saved → Worn.
    private func wornTodayCard(recordsByID: [String: ItemRecord]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Today you're wearing", systemImage: "checkmark.circle.fill")
                .font(Theme.title(18))
                .foregroundStyle(Theme.ink)
            ForEach(wornToday) { entry in
                let outfit = Outfit(orderedIDs: entry.itemIDs) { recordsByID[$0]?.item } ?? Outfit(items: [])
                WornOutfitRow(
                    entry: entry,
                    outfit: outfit,
                    image: { recordsByID[$0]?.cutout },
                    onOpen: { selection = OutfitSelection(outfit: outfit, occasion: entry.occasion) },
                    onRemove: { model.unwear(entry, recorder: FeedbackRecorder(context: modelContext)) }
                )
            }
        }
        .card()
    }

    /// Why there are no suggestions, with the way to add clothes when that is what's missing.
    private func emptyCard(_ message: String, offersAdding: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message)
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
            if offersAdding {
                HStack(spacing: 10) {
                    Button("Take photos") { navigation.addClothes(.camera) }
                        .buttonStyle(.pill(.accent))
                    Button("Choose from library") { navigation.addClothes(.library) }
                        .buttonStyle(.pill(.quiet))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: Stylist

    @ViewBuilder
    private func stylistSection(image: @escaping (String) -> Data?, savedIDs: Set<String>) -> some View {
        switch model.stylistDisplay {
        case .idle:
            VStack(alignment: .leading, spacing: 12) {
                Label("Ask the stylist", systemImage: "sparkles")
                    .font(Theme.title(18))
                    .foregroundStyle(Theme.ink)
                Text(
                    "Claude weighs a dozen options for color, proportion and occasion, then explains its picks."
                )
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
                if consent.isAllowed {
                    Button("Get stylist picks") { askStylist() }
                        .buttonStyle(.pill(.accent))
                } else {
                    // Offering the button and then failing would read as broken: say what it needs instead.
                    Text("It's off because AI is off. Turn it on in Settings, under AI and privacy.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                    Button("Open Settings") { navigation.tab = .settings }
                        .buttonStyle(.pill(.quiet))
                }
            }
            .card()
        case .loading:
            HStack(spacing: 12) {
                ProgressView().tint(Theme.terracotta)
                Text("The stylist is looking through your closet…")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
            }
            .card()
        case .picked:
            SectionTitle(text: "Stylist picks")
            ForEach(model.stylistPicks, id: \.outfit.id) { pick in
                card(for: pick.outfit, image: image, isSaved: savedIDs.contains(pick.outfit.id), reason: pick.reason)
            }
        case let .failed(message):
            VStack(alignment: .leading, spacing: 12) {
                Text(message).font(.callout).foregroundStyle(Theme.terracotta)
                Button("Try again") { askStylist() }
                    .buttonStyle(.pill(.quiet))
            }
            .card()
        }
    }

    private func askStylist() {
        Task { await model.askStylist(closet: closet, profile: profile) }
    }
}

/// Re-run suggestions whenever an input or the closet changes, or the user corrects what FitMe learned on Your
/// style (removes a pairing, brings an outfit back, forgets everything). Not on reactions or their undo, so the
/// list doesn't jump.
struct TodayRefreshKey: Equatable {
    let occasion: Occasion
    /// The slider, the rain and the forecast's range for the day, which a forecast can change on its own: one for a
    /// dry 20° leaves the slider and the rain as they were.
    let weather: Weather
    let palette: Palette
    let feel: TemperatureFeel
    let preferences: StylePreferences
    let correctedAt: Date?
    /// The closet as its owner set it: a piece added, removed or edited (also from an outfit's detail, with this
    /// screen still up) makes the suggestions again. Wearing one doesn't; the list stays put under "Wear this".
    let closet: [Item]

    @MainActor
    init(model: TodayModel, closet: [Item], profile: StyleProfile) {
        occasion = model.occasion
        weather = model.context().weather
        palette = model.palette
        feel = profile.temperatureFeel
        preferences = profile.preferences
        correctedAt = profile.correctedAt
        self.closet = closet
    }

    /// `Item ==` is identity, so the pieces are compared by their tags.
    static func == (lhs: TodayRefreshKey, rhs: TodayRefreshKey) -> Bool {
        lhs.occasion == rhs.occasion && lhs.weather == rhs.weather && lhs.palette == rhs.palette
            && lhs.feel == rhs.feel && lhs.preferences == rhs.preferences
            && lhs.correctedAt == rhs.correctedAt && lhs.closet.count == rhs.closet.count
            && zip(lhs.closet, rhs.closet).allSatisfy { Self.asStyled($0).hasSameTags(as: Self.asStyled($1)) }
    }

    /// The piece without what styles nothing: the colors measured on a watch or jewelry judged by its metal, which
    /// change with a new photo and change no outfit.
    private static func asStyled(_ item: Item) -> Item {
        guard item.isJudgedByMetal else { return item }
        var styled = item
        styled.colors = []
        return styled
    }
}

/// While traveling: a way into today's planned outfit from the bag.
private struct TripInProgressCard: View {
    let trip: TripRecord

    var body: some View {
        let details = trip.details
        let day = details.dayIndex() ?? 0
        let place = details.stop(forDay: day)?.place.name ?? details.name
        NavigationLink {
            TripDetailView(trip: trip)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "suitcase.rolling")
                    .font(.title2)
                    .foregroundStyle(Theme.onTerracotta)
                    .frame(width: 48, height: 48)
                    .background(Theme.terracotta, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Day \(day + 1) of \(details.days.count) in \(place)")
                        .font(Theme.title(17))
                        .foregroundStyle(Theme.ink)
                    Text("Today's outfit is planned from your bag")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkMuted)
                    .accessibilityHidden(true)
            }
            .card()
        }
        .buttonStyle(.plain)
    }
}

#if DEBUG
#Preview {
    TodayView()
        .environment(\.dependencies, .preview())
        .environment(PreviewData.captureModel)
        .environment(PreviewData.onboardingDone)
        .environment(PreviewData.chatModel)
        .environment(AIConsentModel(store: PreviewConsent()))
        .environment(PreviewData.temperatureUnit)
        .environment(AppNavigation())
        .modelContainer(PreviewData.container)
}
#endif
