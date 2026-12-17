import FitEngine
import SwiftData
import SwiftUI

/// Services the app needs, created once at launch and handed to features through the SwiftUI environment.
/// Previews and tests build their own with fakes.
struct AppDependencies: Sendable {
    let secrets: any SecretStore
    /// How this build reaches Claude: Settings asks for an API key only for `.ownKey`.
    let claudeAccess: ClaudeAccessKind
    /// Whether the user allowed sending data to Claude; every Claude request checks it.
    var aiConsent: any AIConsentStoring
    /// The scale temperatures are shown in, once the user picks one; read through `TemperatureUnitModel`.
    var temperatureUnits: any TemperatureUnitStoring
    let outfitGenerator: OutfitGenerator
    let photoProcessor: any PhotoProcessing
    let tagger: any TaggingService
    /// The same tagger as capture's in the app; its own slot so the screenshot stage can give "Before you buy" a
    /// canned one while capture keeps the live one.
    var storeCheckTagger: any TaggingService
    /// Redraws new pieces' photos as studio photos, behind their own permission; nil without FitMe's proxy.
    var studio: (any StudioRendering)?
    /// Draws the user in an outfit; nil where try-on doesn't show (`showsTryOn`), and in previews and tests.
    var tryOn: (any TryOnRendering)?
    /// Whether a piece's picture may go to a try-on: no face in it (`PhotoProcessing.isFaceFree`). Its own slot so
    /// the screenshot stage, whose canned try-on sends nothing, can pass every demo piece whatever Vision answers.
    var tryOnFaceCheck: @Sendable (Data) async -> Bool
    /// "Save to Photos" on a try-on's picture.
    var photoSaver: any PhotoSaving
    /// Try-on attempts that haven't ended clearly, shared by every outfit screen (`TryOnAttempts`).
    let tryOnAttempts = TryOnAttempts()
    /// The outfits a try-on is on its way for, shared by every outfit screen (`TryOnInFlight`).
    let tryOnInFlight = TryOnInFlight()
    /// The photo of the user that try-ons are drawn from: the app's own folder, a temporary one in previews, tests
    /// and the screenshot stage.
    var bodyPhoto: BodyPhoto
    /// This phone's monthly allowances, for "Your AI this month"; nil without FitMe's proxy (own key, or none).
    var aiUsage: AIUsageSource?
    /// Background time and the app's state, for studio photos in flight.
    let appActivity: any AppActivity
    var weather: any WeatherProviding
    let stylist: any OutfitStylist
    var stylistChat: any StylistChat
    let places: any PlaceSearching
    let tripWeather: any TripWeatherProviding
    let capsuleReviewer: any CapsuleReviewing
    let tripPlanner: TripPlanner
    let closetAnalyzer: ClosetAnalyzer
    var calendar: any CalendarReading
    let camera: any PhotoCapturing
    let thumbnails: ThumbnailCache
    /// Whether Settings offers "Export closet".
    let exportVisibility: any ClosetExportVisibility
    /// The order pieces' back photos were changed in, shared by every item screen.
    let backPhotoChanges = BackPhotoChanges()
    /// Reads the look of a piece's back from its back photo, once for every item screen.
    var backReader: BackPhotoReader

    static func live() -> AppDependencies {
        let secrets = KeychainSecretStore(service: Bundle.main.bundleIdentifier ?? "FitMe")
        let accessKind = ClaudeAccessKind.choose(proxyURL: AppEnvironment.proxyURL, environment: .current)
        // One for Claude and studio photos alike, so the device registers its App Attest key once.
        let proxy = AppEnvironment.proxyURL.map {
            ProxyAccess(base: $0, attest: DeviceAppAttest(), secrets: secrets, transport: URLSession.shared)
        }
        let access: any ClaudeAccess = switch (accessKind, proxy) {
        case let (.proxy, proxy?):
            proxy
        case (.ownKey, _):
            OwnKeyAccess(apiKey: { try secrets.read(.claudeAPIKey) })
        default:
            UnavailableAccess()
        }
        let consent = UserDefaultsAIConsent()
        let activity = UIKitAppActivity()
        let studio = proxy.flatMap { liveStudio(proxy: $0, consent: consent, activity: activity) }
        let bodyPhoto = BodyPhoto.live
        let tryOn = proxy.flatMap { proxy in
            showsTryOn(offered: AppEnvironment.offersTryOn, access: accessKind)
                ? liveTryOn(proxy: proxy, consent: consent, photo: bodyPhoto, activity: activity)
                : nil
        }
        let claude = ClaudeClient(
            access: ConsentGatedAccess(inner: access, consent: consent),
            transport: URLSession.shared
        )
        let openMeteo = OpenMeteoTripWeather(transport: URLSession.shared)
        let tagger = ClaudeTaggingService(client: claude)
        let photoProcessor = ImagePipeline()
        return AppDependencies(
            secrets: secrets,
            claudeAccess: accessKind,
            aiConsent: consent,
            temperatureUnits: UserDefaultsTemperatureUnit(),
            outfitGenerator: OutfitGenerator(),
            photoProcessor: photoProcessor,
            tagger: tagger,
            storeCheckTagger: tagger,
            studio: studio,
            tryOn: tryOn,
            tryOnFaceCheck: photoProcessor.isFaceFree(crop:),
            photoSaver: PhotoLibrarySaver(),
            bodyPhoto: bodyPhoto,
            aiUsage: proxy.flatMap { liveAIUsage(proxy: $0, consent: consent) },
            appActivity: activity,
            weather: OpenMeteoWeatherService(locator: CoreLocationLocator(), transport: URLSession.shared),
            stylist: ClaudeStylist(client: claude),
            stylistChat: ClaudeStylistChat(client: claude),
            places: openMeteo,
            tripWeather: openMeteo,
            capsuleReviewer: ClaudeCapsuleReviewer(client: claude),
            tripPlanner: TripPlanner(),
            closetAnalyzer: ClosetAnalyzer(),
            calendar: EventKitCalendar(),
            camera: CameraService(),
            thumbnails: ThumbnailCache(),
            exportVisibility: AppEnvironment.current.closetExportVisibility(),
            backReader: .live(processor: photoProcessor, claude: claude, access: accessKind)
        )
    }

    /// Whether try-on shows at all: only where this build offers it (FitMe β) and reaches FitMe's proxy, which draws
    /// and checks every picture.
    var showsTryOn: Bool {
        Self.showsTryOn(offered: AppEnvironment.offersTryOn, access: claudeAccess)
    }

    static func showsTryOn(offered: Bool, access: ClaudeAccessKind) -> Bool {
        offered && access == .proxy
    }

    /// Studio photos through FitMe's proxy; nil without a proxy URL.
    private static func liveStudio(
        proxy: ProxyAccess,
        consent: any AIConsentStoring,
        activity: any AppActivity
    ) -> (any StudioRendering)? {
        AppEnvironment.proxyURL.map { url in
            ProxyStudio(
                endpoint: url.appending(path: "v1/studio"),
                access: proxy,
                transport: URLSession.shared,
                consent: consent,
                untilForeground: { await activity.untilForeground() }
            )
        }
    }

    /// "Your AI this month" from FitMe's proxy; nil without a proxy URL.
    private static func liveAIUsage(proxy: ProxyAccess, consent: any AIConsentStoring) -> AIUsageSource? {
        AppEnvironment.proxyURL.map { AIUsageSource.live(proxy: proxy, base: $0, consent: consent) }
    }

    /// Try-ons through FitMe's proxy, for the photo kept in `photo`; nil without a proxy URL.
    private static func liveTryOn(
        proxy: ProxyAccess,
        consent: any AIConsentStoring,
        photo: BodyPhoto,
        activity: any AppActivity
    ) -> (any TryOnRendering)? {
        AppEnvironment.proxyURL.map { url in
            ProxyTryOn(
                endpoint: url.appending(path: "v1/tryon"),
                access: proxy,
                transport: URLSession.shared,
                consent: consent,
                photoRevision: { photo.revisionState },
                untilForeground: { await activity.untilForeground() }
            )
        }
    }

    @MainActor
    func makeTodayModel(anchor: Item?, units: TemperatureUnitModel) -> TodayModel {
        TodayModel(
            generator: outfitGenerator,
            weatherService: weather,
            stylist: stylist,
            calendar: calendar,
            units: units,
            anchor: anchor
        )
    }

    @MainActor
    func makeChatModel(context: ModelContext, consent: AIConsentModel) -> ChatModel {
        ChatModel(context: context, stylist: stylistChat, consent: consent)
    }

    @MainActor
    func makeTripWizard(editing trip: TripRecord?) -> TripWizardModel {
        TripWizardModel(existing: trip, weatherService: tripWeather, planner: tripPlanner, calendar: calendar)
    }

    @MainActor
    func makeTripModel(_ trip: TripRecord, context: ModelContext) -> TripModel {
        TripModel(record: trip, planner: tripPlanner, reviewer: capsuleReviewer, context: context)
    }

    @MainActor
    func makeInsightsModel() -> InsightsModel {
        InsightsModel(analyzer: closetAnalyzer)
    }

    @MainActor
    func makeStoreCheckModel(context: ModelContext) -> StoreCheckModel {
        StoreCheckModel(
            processor: photoProcessor,
            tagger: storeCheckTagger,
            analyzer: closetAnalyzer,
            context: context,
            access: claudeAccess
        )
    }

    #if DEBUG
    static func preview() -> AppDependencies {
        let photoProcessor = ImagePipeline()
        return AppDependencies(
            secrets: InMemorySecretStore(),
            claudeAccess: .ownKey,
            aiConsent: PreviewConsent(),
            temperatureUnits: PreviewTemperatureUnit(),
            outfitGenerator: OutfitGenerator(),
            photoProcessor: photoProcessor,
            tagger: PreviewTaggingService(),
            storeCheckTagger: PreviewTaggingService(),
            studio: nil,
            tryOn: nil,
            tryOnFaceCheck: photoProcessor.isFaceFree(crop:),
            photoSaver: FakePhotoSaver(),
            bodyPhoto: BodyPhoto(root: .temporaryDirectory.appending(path: "Preview")),
            appActivity: UIKitAppActivity(),
            weather: PreviewWeatherService(),
            stylist: PreviewStylist(),
            stylistChat: PreviewStylistChat(),
            places: PreviewTripWeather(),
            tripWeather: PreviewTripWeather(),
            capsuleReviewer: PreviewCapsuleReviewer(),
            tripPlanner: TripPlanner(),
            closetAnalyzer: ClosetAnalyzer(),
            calendar: PreviewCalendar(),
            camera: PreviewCamera(),
            thumbnails: ThumbnailCache(),
            exportVisibility: FixedExportVisibility(shows: true),
            backReader: BackPhotoReader(processor: ImagePipeline(), tagger: PreviewBackTagger(), access: .ownKey)
        )
    }
    #endif
}

extension EnvironmentValues {
    @Entry var dependencies = AppDependencies.live()
}

extension BackPhotoReader {
    /// The app's own: backs read by Claude, through the client everything sent to Claude goes through.
    nonisolated static func live(
        processor: any PhotoProcessing,
        claude: ClaudeClient,
        access: ClaudeAccessKind
    ) -> BackPhotoReader {
        BackPhotoReader(processor: processor, tagger: ClaudeBackTagger(client: claude), access: access)
    }
}
