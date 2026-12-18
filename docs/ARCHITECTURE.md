# Architecture

FitMe is a local-first iOS app with two layers:
- **`FitEngine`**, a pure Swift package that decides what looks good and what to pack.
- **The app**, a thin SwiftUI shell around it: UI, persistence, networking and wiring.

```
┌──────────────────────────── FitMe app (SwiftUI, iOS 17+) ────────────────────────────┐
│  Features/Today   Features/Closet   Features/Settings   (Phase 1+: Capture, Trips)    │
│        │                │                  │                                          │
│        ▼                ▼                  ▼                                          │
│   TodayModel      @Query ItemRecord   SettingsModel ──► SecretStore (Keychain)        │
│        │           (SwiftData)                                                        │
│        │   ItemRecord ⇄ Item mapping                                                  │
└────────┼──────────────────────────────────────────────────────────────────────────────┘
         ▼
┌──────────────── FitEngine (pure Swift, no UI / SwiftData / network) ─────────────────┐
│  ColorMath (OKLab/OKLCH, neutrality)                                                 │
│  Item, Outfit, Occasion, Weather, TripDay           ← value types, Sendable          │
│  Rules (hard filters) → OutfitScorer (soft 0–100) → OutfitGenerator (beam search)    │
│  PackingOptimizer (greedy capsule + day plan)        StyleProfile (learned affinity) │
└──────────────────────────────────────────────────────────────────────────────────────┘
```

## Repository layout

| Path | What lives there |
|---|---|
| `project.yml` | XcodeGen spec: targets, the three build configurations, bundle IDs. `FitMe.xcodeproj` is generated and git-ignored. |
| `FitMe/App/` | `FitMeApp` (entry), `RootView` (tabs), `AppDependencies` (service container), `AppEnvironment` (staging/prod switch). |
| `FitMe/Features/<Feature>/` | One folder per screen: the SwiftUI view plus its `@Observable` model. |
| `FitMe/Models/` | SwiftData `@Model` types: `ItemRecord` (closet item, photo and cutout), `CaptureDraft` (unreviewed photo), `StyleProfileRecord` (learned and stated taste), `SavedOutfit` (♥ outfits), and `Persistence` (store setup). |
| `FitMe/Services/` | Side-effecting services behind protocols: `SecretStore` (Keychain), `Claude/ClaudeClient` (Messages API over an `HTTPTransport`, routed by `ClaudeAccess`: proxy, own key, or unavailable; `AppAttest`), `Tagging/ClaudeTaggingService`, `ImagePipeline` (Vision cutout, box crop, colors), `Weather/OpenMeteoWeatherService` + `CoreLocationLocator`, `Stylist/ClaudeStylist`. |
| `FitMe/UI/` | Design system (`Theme` tokens, `Components`: cards, pills, toasts, `ChipButton`), shared views (`ItemThumbnail`, `OutfitCollage`/`OutfitCard`, `ItemEditorSections`), display helpers, `PreviewData` (Debug only). |
| `FitMe/DemoData/` | Staging-only: the menswear demo closet (`DemoCloset.json`) with its product-photo cutouts (`Images/demo-<id>.png`), and the closet-file import (`ClosetImport*`). Excluded from Release. |
| `FitMe/Resources/` | Asset catalog: app icons (prod and staging; light, dark and tinted), the logo and the accent color. |
| `FitMeTests/` | App unit tests (Swift Testing), run in the Debug configuration. |
| `Packages/FitEngine/` | The engine and its tests, plus a frozen fixture closet. |
| `server/claude-proxy/` | The Claude proxy, a Cloudflare Worker (TypeScript): App Attest checks, per-device allowances, forwarding to the Messages API. See "Claude proxy" below. |
| `scripts/` | Release, deploy, verification and icon scripts used by `make` and CI. |
| `.github/workflows/pipeline.yml` | The single CI/CD pipeline. |
| `docs/` | This documentation. Start with [HANDOFF.md](HANDOFF.md). |

## The engine

| Stage | File | Role |
|---|---|---|
| Color | `ColorMath.swift` | Converts hex to perceptual OKLab/OKLCH. Classifies colors as neutral (black, white, grey), soft neutral (navy, denim, camel, khaki, olive) or chromatic. |
| Hard rules | `Rules.swift` | Removes items or outfits that are never acceptable: structure, a formality spread of 3 or more, occasion formality, required sportswear, dress shoes for formal events, warmth against temperature, rain or cold limits, a jacket over a mid layer above 14° (`Weather.allowsStackedLayers`; a mid layer asked for with "Outfits with this" gets the jacket when it is too cold without one, and is never the layer the day doesn't call for), and three pieces that read as denim (`Item.readsAsDenim`: denim cloth, or chambray blue). Two denim pieces in nearly the same wash are marked down in the color score instead. |
| Soft score | `Scorer.swift` | Weighted 0–100 score from color harmony, pattern balance, formality cohesion, occasion fit, weather fit, silhouette balance, statement-piece budget and novelty, then moved by up to `learnedPoints` (8) by learned taste, so it can land a little outside 0–100. The weights are in `ScoreWeights` (`ScoreWeights.swift`). A clash of kinds of clothes (`OutfitScorer.clash` in `StyleCoherence.swift`: kit made for exercise beside a refined piece, or linen under a heavy jacket) scales the blend to 0.88 of itself, which keeps the outfit below great; a run, a hike, the beach and travel have no exercise-kit clash, and a water-resistant jacket on a rainy day is no linen clash. The order (`ranked`) is that score moved by stated taste (up to 6 points) and by a mid layer looser than the jacket over it (`layerFit`, up to 6 points off); neither changes the score itself. The app shows the score as a word (`MatchRating` in `Outfit.swift`: great from 90, good from 82). |
| Generation | `OutfitGenerator.swift` | Beam search: bases (top+bottom or one-piece) → shoes → mid layer → outerwear, keeping the best partial outfits at each step (and the best 3 for each pair of shoes). `suggest` picks a varied top N, each with a different top, and no pair of shoes more than 3 times while other shoes suit the day as well. `allOutfits` is exhaustive, for small pools. |
| Finishing | `Finishing.swift`, `OutfitGenerator+Extras.swift` | Adds the extras (at most one bag, hat, scarf, belt, watch and piece of jewelry) to an outfit after its clothes are chosen. Hard rules decide whether one is worn at all: the occasion, the day's extremes for a hat or scarf, trousers that take a belt, a belt in the shoes' leather from smart casual up, a watch made for the activity, no second bold pattern or statement, and a color and style that go with the clothes. The best of those that pass wins. A watch or jewelry is judged by its metal (`Item.metal`), never by the colors measured on it, which are reflections; it is never one of the colors worn when another extra is judged; and metals worn together are a preference, not a rule. `Outfit.items` is the clothes and `Outfit.extras` the rest; `Outfit.id` is the clothes only, so extras never change which outfit it is, or its score. |
| Packing | `PackingOptimizer.swift`, `Trip.swift` | Groups trip slots by occasion and weather band. Greedily adds the item with the best marginal gain per packing cost, falling back to injecting a whole outfit. Prunes redundant items, then assigns outfits to days. A top or one-piece is used once per laundry cycle. Extras are packed afterwards (`ExtrasPacking.swift`): per kind, the none, one or two that finish the most days, then each day's outfit is finished from the bag. |
| Learning | `StyleProfile.swift`, `ColorFamily.swift` | Item-pair affinities from ♥ / ✕ / "wore it", plus slower color-family pair affinities ("navy with white") that carry a liked look over to other pieces. An outfit's affinity is the average over its pairs, so a liked outfit gets all of its lift and one sharing a single pair gets that pair's share. A ✕ also stores the outfit in `rejectedOutfitIDs`, and the generator never returns it again. Reactions fade with a 90-day half-life from `learnedAsOf`; rejections don't. |
| Closet analysis | `ClosetAnalyzer.swift`, `GapCatalog.swift` | Searches every piece in 17 typical kinds of day (4 occasions × 4 temperatures, plus a beach day) and counts its looks (base and shoes, layers aside). Finds hard-to-style pieces (under 3 looks) and staples from `GapCatalog` that would add outfits the closet can't make yet, each with up to three example outfits to show. The app pictures a staple with its bundled photo (`StaplePhotos`). |

**Determinism:** everything sorts with an id tie-breaker, so the same input gives the same output. Tests depend on
this.

**Performance:** a 66-item closet runs a daily suggestion in about 0.1 s and a 10-day packing plan in under 1 s
(debug build). The app runs suggestions off the main actor (`TodayModel.suggest` is `@concurrent`).

## App data flow

1. SwiftData stores `ItemRecord`s. Views read them with `@Query`.
2. `ItemRecord.item` maps each record to an engine `Item`.
3. Feature models (`TodayModel`) call the engine with `[Item]` plus context and publish the results.
4. Services come from `AppDependencies` through `@Environment(\.dependencies)`. The live default uses the Keychain;
   previews and tests inject fakes (`InMemorySecretStore`).

## Environments

- **Debug and Staging** define `STAGING`: bundle ID `…fitme.staging`, display name "FitMe β", blue icon (production's is
  orange), demo closet available.
- **Release** is production: bundle ID `…fitme`. The demo closet resource is excluded and its code is compiled out;
  `scripts/verify-release.sh` enforces this.
- **The closet as a file** (to test FitMe β on a real closet; reasons in [DECISIONS.md](DECISIONS.md)):
  - Export, in every build (`Services/ClosetFile/`, `Features/Settings/ClosetExport*`): `ClosetSnapshot` copies
    the open store with its photos, `ClosetArchiveWriter` packs it with a manifest into one `.fitmecloset` file
    (an Apple Archive; the type is declared in `Info.plist`), and the share sheet hands it over.
    `ClosetExportVisibility` decides whether Settings shows the row: always in FitMe β, in FitForMe only on a
    TestFlight install.
  - Import, FitMe β only (`DemoData/ClosetImport*`): `ClosetImportReader` unpacks and checks a file,
    `ClosetImport` keeps each import in `Application Support/ClosetImports/<id>/` with small JSON records
    (pending, active, outcome), and `AppEnvironment.makeContainer()` opens the selected store at launch.
    `scripts/verify-release.sh` fails if a Release binary contains any of it.
- See [RELEASE_PROCESS.md](RELEASE_PROCESS.md).

## Capture pipeline (Phase 1)

```
PhotosPicker ─► CaptureModel.importPhotos ─► CaptureDraft(.processing) saved first
                     │  (3 at a time, off the main actor)
                     ├─► ImagePipeline.process ─► photo JPEG, cutout PNG, tagging JPEG, colors (FitEngine.ColorExtractor)
                     └─► ClaudeTaggingService.tags ─► ItemTags (JSON schema built from the engine enums)
                     ▼
           CaptureDraft(.ready / .failed) ─► Inbox ─► DraftReviewView ─► ItemRecord (closet)
```

- **Colors** come from pixels, never from the model. The model tags category, pattern, formality, warmth, fit,
  style and water resistance.
- **Drafts live in their own model** so unreviewed items never reach the closet or the engine.
- **`CaptureModel` lives at app level,** so processing continues across screens and resumes after relaunch.

### Find online

```
DraftReviewView ─► FindOnlineView (brand, item, style number, notes, or a pasted link)
                     └─► ProductQuery.destination ─► ProductBrowserView (visible WKWebView, the owner browses)
                            └─► "Use this page" ─► PageSnapshot (JS) ─► ProductPage (schema.org Product, og: tags, big images)
                                   └─► ProductPickView ─► CaptureModel.useProductPhoto
                                          ─► download ─► ImagePipeline ─► ClaudeTaggingService(listing:) ─► draft
```

- **The owner drives the browser.** Nothing is fetched from a shop except the page they open and the one photo they
  pick, so there is no scraping and no bot protection to get around.
- **Parsing is in Swift** (`ProductPage`), so it is unit-tested; the page script only collects raw data.
- **The shop's listing is sent to the tagger as text** and is trusted over the photo for type, material and fit.
- **The original photo is kept** (`originalImage`); brand and product URL are stored on the draft and the item.
- **Closet items** use the same sheet. `CaptureModel.useProductPhoto(…for: ItemRecord)` keeps the item's id, wear
  history and laundry state, and returns an `ItemRecord.Snapshot` for Undo.
- **`ProductMatchCard`** (`UI/`) is the one entry point on both screens: it explains the feature when unmatched and
  shows the brand, "View page" and "Change" once matched.

## Daily outfits (Phase 2)

- **`TodayModel`** owns the inputs (occasion, feels-like, rain), the suggestions, the session's reactions, and the
  weather and stylist state.
  - With `anchor` set, the same model powers "Outfits with this item".
  - `OutfitPlanner` is the shared view.
- **Weather:** `OpenMeteoWeatherService.forecastHere()` (location rounded to about 1 km) pre-fills the inputs on open.
- **Feedback:** `FeedbackRecorder` writes reactions to `StyleProfileRecord`, saved outfits to `SavedOutfit`, and
  wear history to `ItemRecord`. The profile feeds `OutfitContext.profile`, so liked pairs score higher next time.
  - `TodayModel` keeps hidden and worn as separate sets.
  - Every reaction publishes a `Toast`; ✕ includes an undo.
- **Look:** every color, font and shape comes from `UI/Theme.swift`, and screens compose `UI/Components.swift`.
  Tabs: Today, Trips, Saved, Closet, Settings.
- **When nothing passes every rule:** `Leniency` (`OutfitGenerator+Shown.swift`) names what a search may let go:
  `.none`, `.warmUnderCoat` (a warm coat asked for), `.lightUnderCoat`, `.cold`, in that order, each only when the
  ones before found nothing. Today, trip slots (`slotOutfits`) and packing (`warmestFallback`) share it; the replay
  (`ReplayGrid.Excused`) excuses an outfit only when the earlier passes found nothing.
- **Stylist:** `ClaudeStylist.pick` gets 12 diversified engine candidates as labeled text and returns up to 3
  label-constrained picks with reasons.
- **Extras:** suggestions arrive finished (`OutfitGenerator.suggest`). `OutfitCollage` draws them in a third column
  and `OutfitPiecesCaption` names them. `OutfitDetailView` swaps one, takes it off ("Without it") or adds one back
  (`Swapping.additions`). Stored outfits (`SavedOutfit`, `WearEntry`, `PlannedOutfit`) keep `Outfit.allItems`.

## Trip packer (Phase 3)

- **Data:** `TripRecord` stores a `TripDetails` value as JSON, with its dates mirrored as columns for sorting.
  - `TripDetails` holds the plan the user made (stops with nights, start date, laundry, luggage, one `TripDayPlan`
    per day with occasions and `DailyWeather`).
  - It also holds what FitMe made from it: packed item ids, one `PlannedOutfit` per occasion per day, the
    packing-list ticks, and the `TripDebrief`.
  - `mustPackItemIDs`: pieces the user brings for sure, chosen in the wizard or added to the bag by hand (leaving a
    piece out drops it). Every pack and repack starts from them.
  - `laidOut()` turns stops and nights into days (one per night plus the day home). Days point at their stop by id,
    and keep their occasions and weather when an edit doesn't change them.
- **Weather:** `OpenMeteoTripWeather` searches cities (Open-Meteo geocoding) and returns per-day weather.
  - Days within 16 days use the forecast.
  - Later or past days use "typical" weather: the same dates averaged over the last 3 years from the archive API,
    with rain chance as the share of those years it rained.
  - The engine dresses each day for the middle of its feels-like range (`DailyWeather.dressFor`).
- **Packing:** `TripPlanner` wraps the engine off the main actor.
  - `pack` runs `PackingOptimizer.pack` with the luggage limits (carry-on: 2 shoes, 1 coat), laundry, the style
    profile, `packedUnworn` from finished trips, and `mustPack` (never pruned).
  - `replan` runs `PackingOptimizer.plan(packed:)` after the user leaves an item out, brings some, or applies a
    stylist change. Worn outfits are kept.
  - `alternatives` powers Swap via `OutfitGenerator.alternatives(to:)`, which leads with a different top.
  - `markingRepeats` flags outfits that repeat a top or statement piece within a laundry cycle.
- **Screens:**
  - `TripsView`: the list.
  - `TripWizardView` with `TripWizardModel`: stops, dates, laundry and luggage, then "Bringing for sure" and each
    day's occasions, then pack.
  - `TripDetailView` with `TripModel`: headline, trip mode ("Today in…", wear, swap), days, packing list,
    stylist check, debrief.
  - Packing-list rows: tap to tick, press and hold for a preview (the piece, its details, the days it's planned
    for), swipe left to leave at home (`SwipeActionRow` in `UI/`).
  - `ItemPickerSheet` (multi-select by category, on `ItemSelectionGrid`) serves "Add from closet" and "Bringing for
    sure"; the debrief uses the same grid.
  - Today shows a card linking to a trip in progress.
- **Stylist check:** `ClaudeCapsuleReviewer` sends the day plan, the packed pieces (`P1…`) and the rest of the
  closet (`C1…`) as text. The schema only allows those labels (or `none`), so every suggested change maps to a real
  item and applies with one tap through `TripModel.apply`.
- **Learning:** a finished trip's debrief records what was worn. Each trip an item came home unworn adds a third to
  its packing cost (`PackingOptions.packedUnworn`).

## Learning and insights (Phase 4)

- **Taste:** `FeedbackRecorder` still records every reaction, now into item pairs and color-family pairs. One ✕
  keeps that outfit out for good (`StyleProfile.rejectedOutfitIDs`) and only nudges its pairs, and one ♥ brings a
  look just outside the top five in without reordering everything near it (engine tests `LearningTests`,
  `LearningReachTests`). `resetLearning()` forgets what was learned (`forgetLearned(asOf:)`); stated taste, the temperature setting,
  saved outfits and wear history stay.
- **Insights screen:** Closet → Insights (`InsightsView`, `InsightsModel`). The analysis runs off the main actor
  (about 0.25 s for the 50-piece demo closet in a release build) every time the screen opens or the closet changes.
  Sections:
  - the headline (pieces and looks)
  - best next buy
  - hard to style
  - workhorses
  - resting (never worn after 14 days, or not worn for 60)
- **Your style:** `Features/Style/` (`StyleView`, `StylePreferencesEditor`, `PieceFitsView`, and `StyleSummary`
  for the parts worked out apart from the screen). Opened from Settings only (`YourStyleSection`, whose footer is
  `StyleSummary.line`); a new user sets it in onboarding.
  - Whose clothes FitMe styles is `StylePreferences.wardrobe` (`Wardrobe`: menswear, womenswear, both; nil until
    chosen, and nil behaves as menswear). It isn't taste: the rules read it as `OutfitContext.wardrobe` (formal's
    jacket, skirts at work), `ClosetAnalyzer` and `GapCatalog.staples(for:)` pick the staples by it, and the
    stylist prompts and Find online follow it. Dropping stated taste keeps it.
  - Stated taste is `StylePreferences` inside `StyleProfile`: colors loved and avoided, styles, and a fit leaning
    (fitted or relaxed). It changes `ScoreBreakdown.ranked`, which every ordering reads
    (`ScoredOutfit.rankScore`), and never `total`, which ratings and thresholds read.
  - `ScoreBreakdown.fitPoints` says how much of `ranked` the fit leaning added, so Today's card can say why an
    outfit moved up.
  - Corrections (`StyleProfile+Corrections.swift`) are dated, so taking back an older reaction leaves them alone,
    and Today re-runs its suggestions when `correctedAt` changes (`TodayRefreshKey`).
  - The plan, the rules and the review history: [STYLE_PLAN.md](STYLE_PLAN.md).
- **Wear history:** `FeedbackRecorder.wear` writes a `WearEntry` (outfit, occasion, date, and each piece's earlier
  `lastWorn`) and `unwear` reverses it exactly. Today shows today's entries and toggles "Wearing today"; Saved →
  Worn lists every entry by day.
- **Wear photos:** a wear can carry a photo of the person in the outfit (`WearEntry.photo`, external storage,
  prepared by `WearPhoto`). `OutfitLook` is how an outfit is drawn on cards, rows and the detail sheet: the
  `OutfitCollage`, and as a second page the latest photo kept of that outfit (`WearEntry.latestWithPhoto`), or the
  row's own wear. `WearPhotoButton` adds, replaces and removes it from the camera (`CameraPicker`) or the library.
  A trip's card finds the wear its plan logged with `TripWearReader` (`PlannedOutfit.wearID`). Nothing sends the
  photo anywhere.
- **Stylist chat** ([CHAT_PLAN.md](CHAT_PLAN.md)): `Features/Chat`. One `ChatModel` for the app session (made by
  `FitMeApp`, read from the environment) owns the conversation: `ChatMessage` records (SwiftData; up to four photos
  in external storage, the first in `photo` and the rest in one blob, read through `photos`; outfits as JSON), one
  message at a time, retry, and New chat. `StylistChat` (`ClaudeStylistChat`) sends
  one structured request per message: the closet numbered in the system prompt (`NumberedCloset`), up to 10 earlier
  exchanges as text, the new message and its photos (only the newest message carries any; with several, each
  follows a "Photo N:" line); it decodes the reply into outfits that pass
  `Rules.compositionViolations`. The chat has its own permission (`AIConsentModel.chatMaySend`). The proxy's `chat`
  feature validates the shape (`validate.ts`).
- **Outfit detail:** `OutfitDetailView` (a sheet from any outfit card in Today, Saved, Worn or a trip day) lists the
  pieces in wearing order with colors, dress code, warmth and fit, each linking to its item.
- **Batch camera:** `CameraService` (actor, AVFoundation) behind `PhotoCapturing`; `BatchCameraModel` keeps the
  shots and hands them to `CaptureModel.importPhotos` as loaders, so camera photos take the same path as library ones.
- **Closet filters:** `ClosetFilter` (category, search, colors, dress codes, brands; any pick within a kind, all
  kinds together) and `ClosetFilterSheet`.
- **Swap one item:** `OutfitGenerator.swaps(replacing:in:from:context:)` (same slot, plus going without a layer);
  `OutfitDetailView.Swapping` connects it to Today, which replaces the suggestion in place.
- **Calendar hints:** `EventKitCalendar` (an actor around `EKEventStore`) reads the rest of today's events once the
  user taps "Use my calendar" on Today. `OccasionHint` maps titles to occasions with English and Hebrew keywords,
  most demanding dress code first, on device. Today shows up to three events with "Dress for it", which switches
  the occasion. Nothing prompts for access until the user asks. The trip wizard uses the same reader for new days, but
  only when access was already granted.

## Claude proxy (launch milestone M1)

```
 app ── ClaudeClient ── ProxyAccess ──► Worker /v1/messages ──► Anthropic Messages API (Nadav's key)
                          │  first use: GET /v1/attest/challenge, attestKey, POST /v1/attest
                          │  each request: x-fitme-key-id + x-fitme-assertion (App Attest over the body)
                          │  Simulator (Staging only): x-fitme-install-id instead
                          ▼
              DeviceLedgerObject (one per device): key, counter, uses this month per feature
              DailyLedgerObject (one): tokens today, against DAILY_TOKEN_CAP
```

- **App:** `ClaudeAccessKind.choose` picks the route at launch from `FITME_PROXY_URL` (project.yml → Info.plist
  `FitMeProxyURL`): the proxy when set; otherwise the user's own key in Debug/Staging, and "unavailable" in Release.
  Features name themselves (`x-fitme-feature`: tag, stylist, bag). A 401 `attestation_failed` forgets the key and
  re-attests once. `ProxyAccess` asks App Attest for one assertion at a time, retries Apple's passing failures
  (`DCError` 0, 3, 4) twice, and replaces a key Apple no longer has once per launch (see DECISIONS, 2026-12-12).
- **Worker** (`server/claude-proxy/src`): `handler.ts` routes; `validate.ts` lets through only the request shapes the
  app sends; `attest.ts` verifies attestations (chain to Apple's root, nonce, key ID, App ID, counter 0,
  environment) and assertions (signature over the body, App ID, rising counter); `device.ts` and `ledger.ts` count
  allowances; `worker.ts` wires Durable Objects and the Anthropic SDK. Errors use the Messages API error shape with
  FitMe types (`allowance_exceeded`, `daily_cap`, `ai_paused`, `attestation_failed`, `attestation_required`).
- **Tests:** `npm test` (`make test-proxy`) builds a fake Apple chain and runs real attestation and assertion checks
  against it; the real Apple root is used to show a fake chain is refused.

