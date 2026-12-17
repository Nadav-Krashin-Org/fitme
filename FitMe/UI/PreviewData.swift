#if DEBUG
import AVFoundation
import FitEngine
import Foundation
import SwiftData
import UIKit

/// A tiny closet for SwiftUI previews. Debug builds only; separate from the staging demo closet so previews stay
/// fast and stable.
@MainActor
enum PreviewData {
    static let items: [Item] = [
        Item(
            id: "p1",
            name: "White tee",
            category: .top,
            colors: [ItemColor(hex: "#F5F5F2")],
            formality: 1,
            warmth: 1
        ),
        Item(
            id: "p2",
            name: "Navy sweater",
            category: .top,
            colors: [ItemColor(hex: "#22304D")],
            formality: 3,
            warmth: 3
        ),
        Item(
            id: "p3",
            name: "Dark jeans",
            category: .bottom,
            colors: [ItemColor(hex: "#2C3E5C")],
            formality: 2,
            warmth: 3
        ),
        Item(
            id: "p4",
            name: "Beige chinos",
            category: .bottom,
            colors: [ItemColor(hex: "#C8B48F")],
            formality: 3,
            warmth: 2
        ),
        Item(
            id: "p5",
            name: "White sneakers",
            category: .shoes,
            colors: [ItemColor(hex: "#F4F4F2")],
            formality: 2,
            warmth: 2
        ),
        Item(
            id: "p6",
            name: "Brown loafers",
            category: .shoes,
            colors: [ItemColor(hex: "#6B4226")],
            formality: 4,
            warmth: 2
        ),
        Item(
            id: "p7",
            name: "Denim jacket",
            category: .outerwear,
            colors: [ItemColor(hex: "#4F6E92")],
            formality: 2,
            warmth: 2
        ),
    ]

    static let container: ModelContainer = {
        do {
            let container = try Persistence.makeInMemoryContainer()
            for item in items {
                container.mainContext.insert(ItemRecord(item: item))
            }
            return container
        } catch {
            fatalError("Preview container failed: \(error)")
        }
    }()

    /// A draft waiting for review, and a product page it could be matched to.
    static let productDraft: CaptureDraft = {
        let draft = CaptureDraft(originalImage: Data())
        draft.status = .ready
        draft.tags = ItemTags(
            name: "Navy t-shirt",
            category: .top,
            subcategory: "t-shirt",
            pattern: .solid,
            formality: 2,
            warmth: 1,
            fit: .regular,
            isStatement: false,
            styleTags: [],
            waterResistant: false
        )
        container.mainContext.insert(draft)
        return draft
    }()

    static let productPage = ProductPage(snapshot: PageSnapshot(
        url: "https://example.com/p/broken-in-tee",
        title: "Broken-in tee",
        jsonLD: [],
        meta: ["og:title": "Broken-in tee", "og:image": "https://example.com/tee.jpg", "og:description": "Soft."],
        images: []
    ))

    static let captureModel = CaptureModel(
        processor: ImagePipeline(),
        tagger: PreviewTaggingService(),
        studio: nil,
        studioConsent: PreviewConsent(),
        activity: UIKitAppActivity(),
        transport: URLSession.shared,
        context: container.mainContext
    )

    static let temperatureUnit = TemperatureUnitModel(store: PreviewTemperatureUnit(), locale: .current)

    /// Previews skip onboarding.
    static let onboardingDone = OnboardingModel(
        store: PreviewOnboarding(),
        hasClothes: true,
        owedAIExplanation: nil
    )
    static let chatModel = AppDependencies.preview().makeChatModel(
        context: container.mainContext,
        consent: AIConsentModel(store: PreviewConsent())
    )
}

struct PreviewOnboarding: OnboardingStoring {
    func isDone() -> Bool {
        true
    }

    func markDone() {}

    func savedStep() -> Int? {
        nil
    }

    func save(step _: Int) {}
}

/// Answers instantly with plausible tags, so previews never call the network.
struct PreviewTaggingService: TaggingService {
    func tag(jpeg _: Data, listing _: String?) async throws -> TaggedPhoto {
        var tags = ItemTags.blank
        tags.name = "Preview item"
        tags.subcategory = "t-shirt"
        return TaggedPhoto(tags: tags, itemBox: nil)
    }
}

/// Every back is plain, instantly.
struct PreviewBackTagger: BackTagging {
    func readBack(jpeg _: Data, name _: String, category _: ItemCategory) async throws -> BackLook {
        BackLook(pattern: .solid, isStatement: false)
    }
}

/// Mild and dry, instantly.
struct PreviewWeatherService: WeatherProviding {
    var locationAccess: LocationAccess {
        .granted
    }

    func forecastHere() async throws -> DayForecast {
        DayForecast(feelsLikeNowC: 17, feelsLikeMinC: 12, feelsLikeMaxC: 21, precipitationChance: 0.2, airNowC: 18)
    }
}

/// A camera with no viewfinder whose every shot is a plain grey square.
struct PreviewCamera: PhotoCapturing {
    var access: CameraAccess {
        .granted
    }

    var previewSession: AVCaptureSession? {
        nil
    }

    func requestAccess() async -> Bool {
        true
    }

    func start() async throws {}

    func stop() async {}

    func capturePhoto() async throws -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).pngData { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }
}

/// A calendar with dinner tonight.
struct PreviewCalendar: CalendarReading {
    var access: CalendarAccess {
        .granted
    }

    func requestAccess() async -> Bool {
        true
    }

    func events(from start: Date, to _: Date) async -> [CalendarEvent] {
        [CalendarEvent(title: "Dinner at Nopi", start: start.addingTimeInterval(4 * 3600), isAllDay: false)]
    }
}

/// Picks the first candidate with a canned reason.
struct PreviewStylist: OutfitStylist {
    func pick(
        from candidates: [ScoredOutfit],
        context _: OutfitContext,
        unit _: TemperatureUnit
    ) async throws -> [StylistPick] {
        candidates.prefix(1).map { StylistPick(outfit: $0, reason: "Calm neutrals with one warm accent.") }
    }
}

/// Answers with canned words and one outfit from the closet it's given: its first top, bottom and shoes.
struct PreviewStylistChat: StylistChat {
    func reply(to _: String, photos: [Data], history _: [ChatExchange], brief: ChatBrief) async throws -> ChatReply {
        let pieces = NumberedCloset(brief.closet).pieces
        let outfit = Outfit(items: [ItemCategory.top, .bottom, .shoes].compactMap { category in
            pieces.first { $0.category == category }
        })
        let outfits = Rules.compositionViolations(of: outfit).isEmpty
            ? [ChatOutfit(outfit: outfit, occasion: .smartCasual, why: "Easy neutrals that work for dinner.")]
            : []
        return ChatReply(
            text: "The navy and white work well together. For tonight, try this:",
            photoDescription: photos.isEmpty ? nil : "Navy crew tee, dark jeans, white sneakers",
            outfits: outfits
        )
    }
}

struct PreviewTripWeather: PlaceSearching, TripWeatherProviding {
    func places(matching query: String) async throws -> [Place] {
        [
            Place(name: "Lisbon", detail: "Portugal", latitude: 38.72, longitude: -9.14),
            Place(name: "Porto", detail: "Portugal", latitude: 41.15, longitude: -8.61),
        ].filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
    }

    func dailyWeather(at _: Place, days: [Date]) async throws -> [DailyWeather] {
        days.indices.map { index in
            DailyWeather(
                feelsLikeMinC: 12 + Double(index % 3),
                feelsLikeMaxC: 20 + Double(index % 3),
                precipitationChance: index == 2 ? 0.6 : 0.1,
                source: .forecast
            )
        }
    }
}

struct PreviewCapsuleReviewer: CapsuleReviewing {
    func review(_ details: TripDetails, closet _: [Item], unit _: TemperatureUnit) async throws -> CapsuleReview {
        CapsuleReview(
            verdict: "A tight, neutral bag: every top works with both bottoms.",
            changes: details.packedItemIDs.prefix(1).map {
                CapsuleReview.Change(leaveOut: $0, bring: nil, why: "It only makes one outfit.")
            }
        )
    }
}

/// Previews show Celsius, whatever the Mac's region.
struct PreviewTemperatureUnit: TemperatureUnitStoring {
    func read() -> TemperatureUnit? {
        .celsius
    }

    func write(_: TemperatureUnit) {}
}

/// Previews act as if the user already allowed Claude, the chat, studio photos and try-on.
struct PreviewConsent: AIConsentStoring {
    func read() -> AIConsent {
        .allowed
    }

    func write(_: AIConsent) {}

    func readChat() -> AIConsent {
        .allowed
    }

    func writeChat(_: AIConsent) {}

    func readStudio() -> AIConsent {
        .allowed
    }

    func writeStudio(_: AIConsent) {}

    func readTryOn() -> AIConsent {
        .allowed
    }

    func writeTryOn(_: AIConsent) {}
}

/// "Your AI this month" part-way through a month, with the chat nearly used up.
struct PreviewAIUsage: AIUsageReading {
    func read() async throws -> AIUsageRead {
        AIUsageRead(snapshot: snapshot, device: nil)
    }

    private var snapshot: AIUsageSnapshot {
        AIUsageSnapshot(
            asOf: .now,
            resetsAt: .now.addingTimeInterval(14 * 86400),
            features: [
                .tag: AIUsageCount(used: 12, allowed: 500, remaining: 488),
                .studio: AIUsageCount(used: 40, allowed: 300, remaining: 260),
                .stylist: AIUsageCount(used: 3, allowed: 60, remaining: 57),
                .chat: AIUsageCount(used: 95, allowed: 100, remaining: 5),
                .bag: AIUsageCount(used: 0, allowed: 20, remaining: 20),
                .tryon: AIUsageCount(used: 5, allowed: 30, remaining: 25),
            ],
            refusals: AIUsageRefusals(used: 2, allowed: 10),
            tryOnAvailable: true
        )
    }
}
#endif
