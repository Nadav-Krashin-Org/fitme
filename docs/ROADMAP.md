# Roadmap

The product plan, by phase. Tick items as they land, and keep [HANDOFF.md](HANDOFF.md) in sync.

**Goal:** stop overpacking. FitMe knows your closet, suggests outfits that look good (color, formality, weather,
occasion), and packs the **smallest set of items that covers a trip**.

**Decisions so far:** personal tool first; native iOS; Claude vision for tagging and styling judgement; flat-lay
collages now, try-on later. The reasoning is in [DECISIONS.md](DECISIONS.md).

## Phase 0: Foundations ✅

- [x] `FitEngine`:
  - color math
  - rules
  - scorer
  - generator
  - packing optimizer
  - style profile
  - 25 tests
- [x] Swift 6 strict concurrency, Swift Testing, SwiftFormat and SwiftLint, Makefile.
- [x] XcodeGen project with Debug, Staging and Release, separate bundle IDs, and staging and prod icons.
- [x] App shell:
  - Today (suggestions by occasion and weather)
  - Closet (grid by category)
  - Settings (Claude API key in Keychain, demo closet in staging)
- [x] CI/CD pipeline: lint, tests, Release demo-data guard, TestFlight deploy for staging and production.
- [x] One-time account setup (Nadav): see [RELEASE_PROCESS.md](RELEASE_PROCESS.md#one-time-setup-owner-nadav).
- [x] First TestFlight upload of FitMe β (Staging build 8, 2026-11-06).
- [ ] Install FitMe β from TestFlight on the phone (Nadav adds himself as an internal tester).

## Phase 1: Closet capture (make-or-break)

Goal: catalog about 100 items in **under 60–90 minutes**, with at least 85% of tags right.

- [x] `Services/Claude/ClaudeClient`:
  - Messages API over `URLSession`
  - base64 image blocks
  - `output_config.format` JSON schema
  - `fallbacks: "default"`
  - an `HTTPTransport` protocol faked in tests
- [x] `Services/Tagging`: `ClaudeTaggingService`
  - `claude-opus-5-5` at low effort; the model is one constant
  - schema generated from the engine's enums
  - out-of-range values rejected
- [x] `Services/ImagePipeline`:
  - Vision subject lift → 512 px transparent PNG cutout and a 1024 px JPEG on white for tagging
  - colors from the cutout via `FitEngine.ColorExtractor` (OKLab k-means)
  - falls back to the full photo when Vision can't lift a subject
- [x] `ItemRecord` stores the photo and the cutout (`.externalStorage`). New `CaptureDraft` model for unreviewed
  items.
- [x] `Features/Capture/CaptureModel`:
  - multi-select import from Photos
  - drafts saved before processing
  - three processed at a time
  - resumes after relaunch
  - retry on failure
- [x] Inbox and review:
  - each draft pre-filled
  - "Add to closet" jumps to the next draft
  - "Accept all" for drafts that look right
- [x] Item detail and edit (saved on leaving the screen), delete, laundry toggle. Closet filters by category, plus
  name search.
- [x] `ItemThumbnail` shows the cutout when one exists, including in Today's suggestions.
- [x] **In-app batch camera** (2026-11-14): Closet → + → Take photos. Shoot one item after another (up to 40), remove
  the last shot, then Done sends them all to the inbox. Verified only by tests and the simulator's no-camera screen.
- [ ] Try the batch camera on the phone (Nadav).
- [x] Closet filters (2026-11-14): color, dress code and brand (brands come from Find online), plus search by name or
  brand.
- [x] **Find online** (2026-11-14): from the review screen, type the brand and what you know (or paste a link),
  browse to the product page in the app, pick a photo; the item is re-cut and re-tagged from the shop's listing.
- [x] Find online from closet items too (2026-11-14), with Undo; wear history and laundry state are kept. A card
  explains it ("Use the shop's photo") and, once matched, shows "Matched to <brand>" with View page and Change.
- [ ] Real-world hit rate: try Find online on 10 real items across brands (J.Crew, Uniqlo, Levi's, COS…).
- [x] First real trial (Nadav, about 10 photos, 2026-11-06): tags fine and flow fast. Fixed:
  - worn photos kept the face and legs → crop to Claude's item box
  - the inbox looked empty during import → importing row and banner
  - re-adding created duplicates → SHA-256 fingerprints skip them
- [ ] Re-check worn-photo cutouts after the crop fix, and time a full closet (target under 90 minutes for 100
  items).
- [x] Studio photos (Nadav, 2026-12-05): any casual photo comes out looking like a shop photo. The phone corrects
  light, picks the piece, turns it upright and frames it; Google's image model redraws it flat and clean, checked
  by color.
  - [x] A real redraw on Nadav's three photos through the staging proxy; tune the prompt and thresholds.
  - [x] Nadav tries it on FitMe β on his iPhone (build 127, 2026-12-07: both worn photos got studio photos).
  - [x] A cropped upload is checked for a face on the phone before it's sent (2026-12-07).
  - [ ] The face check tried on Nadav's iPhone with worn photos.
  - [x] Production proxy with the Google key (deployed 2026-12-05; a real redraw through it is checked with the next
    release).

## Phase 2: Outfit engine in daily use

Goal: at least 70% of top-5 suggestions rated "I'd wear that" over two weeks.

- [x] Flat-lay collage (`UI/OutfitCollage`): top or one-piece over bottom on the left; outerwear, mid layer and
  shoes on the right. Used in `OutfitCard`.
- [x] `Services/Weather`:
  - Open-Meteo forecast for the current location, rounded to about 1 km, when-in-use permission
  - fills feels-like and rain on open
  - manual edits still work
- [x] Feedback: 👍 / 👎 / "Wear this" on every card.
  - Stored in `StyleProfileRecord` (affinities) via `FeedbackRecorder`.
  - "Wear this" updates `wearCount` and `lastWorn`, so novelty rotates items.
  - 👎 hides the outfit for the session.
- [x] Claude stylist (`Services/Stylist/ClaudeStylist`):
  - on demand ("Ask the stylist")
  - picks up to 3 of 12 engine candidates with one-line reasons
  - text-only descriptions with color names
  - the schema only allows candidate letters
- [x] "Outfits with this" from item detail (`TodayModel.anchor` → `mustInclude`).
- [x] Engine taste fixes: statement pieces rotate in packing, and light dresses stay out of the cold.
- [x] Saved outfits (♥), hide with Undo (✕), and a toast for every reaction. Separate worn state (fixes like
  resetting wear).
- [x] Warm editorial redesign across every screen, plus a menswear demo closet with AI product photos.
- [x] "Swap one item" (2026-11-14): from an outfit's pieces on Today, swap any piece (or leave off a layer).
- [x] Outfit quality pass, round 1 (2026-11-14): shoes, neutral-first color with a mood, whole-body weather, rain.
- [ ] Outfit quality pass, round 2: formal and work dress codes, beach and sport kits, style coherence, the day's
  temperature range, tagging warmth scale, fabric, rotation, a richer stylist brief.
- [ ] Outfit quality, Nadav's batch of 2026-12-14:
  - [x] A. Pieces that don't belong together (varsity over linen, running shoes with a wool shirt jacket): every
        tag counts, and a clash keeps an outfit below great.
  - [x] B. Warmth: "nothing warm enough" for the olive half-zip at feels +8° when he runs warm; long trousers
        "Great" at 31°.
  - [x] C. Tagging: retro trainers aren't sporty, running gear is formality 1 ("Gym & lounge"). New pieces only;
        existing tags wait for Nadav's yes.
  - [ ] C, the rest: the two color misses (brown wool shirt jacket as Black, lime Hokas as Beige), after his photos.
  - Batch 2 (Nadav, 2026-12-14: tags and labels):
    - [x] Set an item's colors by hand on its screen (dress code and style were already editable there).
    - [x] A style filter in the Closet, beside color, dress code and brand.
    - [x] Show the style "sporty" as "Workout" (Nadav: "Workout is good") and explain dress code vs style in the guide.
    - [x] The demo closet tags the grey hoodie, green fleece and navy rain shell as Workout; by the guide they aren't.
      Changing them moves them out of Sport and Hike days: needs its own check.
    - [x] The Style ⓘ opens the guide at its top, not at Styles.
  - [ ] Today can flash "Nothing in your closet suits…" just after launch, before its suggestions.
  - [x] Sport warmth by activity (run 6°, gym or yoga 2°, hike 3°) and a running half-zip in the demo closet
        (2026-12-18).
  - [x] A new piece named olive or khaki that measures just grey is read as olive or khaki (2026-12-18).
  - Batch 4 (Nadav, 2026-12-14: small UI):
    - [x] Long-press a piece in Insights for a bigger preview ("Open" goes to its screen; a staple offers "See
      examples").
    - [x] "Use today's weather" on Today after the temperature or rain was changed by hand.
    - [x] A back photo for an item (shown beside the front on its screen; carried in closet exports).
    - [x] The back photo counts in outfits (2026-12-16): Claude reads the back's pattern and statement from the
      piece alone; scoring, dress code, extras and trip washing judge each outfit from behind too. Not checked on a
      phone: Vision's person and face checks on a real back photo.
    - [ ] Back colors in color harmony (left out for now, Nadav 2026-12-16).
  - [ ] "Outfits with this" on the item screen shows a faint mark where its chevron should be (before batch 4 too).
  - [ ] At larger text Today's "Mixed" color chip breaks as "Mixe / d" (not checked against earlier builds).
  - Batch 3 (Nadav, 2026-12-15: "usually a tee under an open shirt", a tee under a pulled-on long sleeve also
    works, a short sleeve over a long sleeve "sometimes"; Closet groups tops by sleeve too). No item re-tagged:
    sleeve and an open front are read from each piece's name and type.
    - [x] Phase 0: the closet replay's check in CI, on the demo and women's test closets only.
    - [x] Phase 1: two tops in one outfit (outer and inner, kept in order); an open shirt over a tee; Closet's tops
      grouped by sleeve; a "Sleeves" correction on the item screen. Also: a sweater never goes with shorts.
    - [x] The outfit screen labels both tops "Top": now "Worn over" and "Worn under" (Phase 3).
    - [x] Phase 2: a tee under a pulled-on long sleeve (henley, long-sleeve tee), on days it's worth the warmth.
    - [x] The replay's grid has no 11–17° day: a 15° day added (Phase 3).
    - [x] Phase 3: a short sleeve over a long sleeve, casual and travel, below 18°, at most one in a list, never
      first on a tie; the same two tops never both ways round in one list.
    - [x] The CI job "Lint & test" ran past its 45-minute limit on Phase 2's push; raised to 60 (Nadav's yes).
  - [x] D. "Lounge" as "Gym & lounge", and a guide to dress codes, occasions and styles (ⓘ on Today and the filter).
  - [x] E. A short "why this outfit" line on the outfit screen.
  - [ ] "Gym & lounge" (a dress code) and "sporty" (a style) read like the same thing (Nadav, 2026-12-14: "What
        does gym and lounge mean? And what is the difference from sporty"). A running tee is both, a hoodie is Gym &
        lounge but not sporty, and nothing explains it. Plan first (rename the style, explain it in the ⓘ guide, or
        reshape the two), reviewed with Codex; build only on his yes. Existing item tags change only with his yes.
  - [x] Demo closet: everyday pieces are Casual, not "Gym & lounge" (found in the Simulator check).
  - [x] Heavy coats lose ground on mild days (found in the same check).
  - [x] The closet replay (`make closet-replay FILE= OUT=`): the engine over a fixed grid of days on an exported
    closet, with a report of what looks wrong. First run on Nadav's export of 2026-12-14: nothing flagged except no
    outfit on any Formal day.
  - [x] Formal days offer nothing on Nadav's closet (replay, 2026-12-14): his closet has no dress trousers, dress
    shoes or tailored jacket. Today now says what the occasion takes and shows the closest outfits under it
    (2026-12-15; Nadav: "Keep Formal strict", "Show the outfits it can make and show a note").
  - [x] Closest outfits rank by the stand-in occasion's own score, not by how dressy they are: on his closet a dry
    32° Formal day leads with a knit polo and cargo shorts (found in the replay, 2026-12-15). Now closest to the
    occasion asked for first (2026-12-15; Nadav: "rank it to whatever fits the occasion").
  - [ ] The closest-outfit search's look-ahead: the tee paired under an open shirt is still picked by the stand-in's
    score, and a partial outfit isn't judged by the shoes it can actually wear or a blazer added later (Codex,
    2026-12-15; the usual search runs beside it, so nothing is lost against before).
  - [x] The replay's check (`make test-replay`) runs in CI (Nadav's yes, 2026-12-15).
  - [ ] Outdoor gear at Casual ranks high on city casual days (hiking boots with jeans); not seen on Nadav's closet in the replay (his casual days lead
    with sneakers); still true of the demo closet.
  - [ ] An outfit brought back after ✕ can stay out of Today's top five (its color nudge fades; see HANDOFF).
  - [ ] Extras mix by every tag too (they still use the best pair).
  - [ ] "Wear this piece on a trip day" (`TripInProgress`) gets no jacket allowance for a mid layer asked for.
  - [ ] A denim jacket with no rain cover still rates great on a rainy day; only the weather score keeps it out.
- [ ] Two weeks of daily use to measure the goal (Nadav).

## Phase 3: Trip packer (the differentiator)

Goal: on a real trip, wear at least 90% of what's packed, while packing noticeably less than usual.

- [x] Trip wizard: cities (Open-Meteo search) with nights, start date, per-day occasions, laundry, luggage
  (carry-on: 2 pairs of shoes, 1 coat).
- [x] Open-Meteo forecast per day up to 16 days out, and typical weather (last 3 years) beyond it.
- [x] Packing result: "N pieces → M outfits", day-by-day collages, a packing list with tick-off and `Essentials`.
- [x] Edit the bag: leave out, add from the closet, swap a planned outfit. Each change replans the days, with Undo.
  Repeated tops within a laundry cycle are flagged.
- [x] Claude capsule review ("Check my bag"): verdict plus up to 4 label-constrained changes, applied with one tap.
- [x] Trip mode: "Today in…" with wear and swap; a Today card links to the trip in progress.
  - [x] Keeps its dates in another time zone: days are kept at noon on their dates (Nadav in Milan, 2026-12-04).
  - [x] Changing the bag during the trip (Nadav, 2026-12-04): pieces bought or added mid-trip wait under "New in
    your bag" with the soonest outfit they suit; taking one out changes only the days to come that wore it.
  - [x] A day left with no outfit mid-trip has "Choose an outfit" (2026-12-07).
  - [ ] Edit trip during a trip: plan from the bag and keep the days already begun.
- [x] Post-trip debrief: what you actually wore. Unworn pieces cost more to pack next time.
- [x] Beta feedback while packing (2026-12-02): "Bringing for sure" pieces in the wizard, multi-select "Add from
  closet", long-press preview and swipe to leave at home on the packing list; hand-added pieces survive a repack.
- [ ] A real stylist check with Nadav's API key (only fakes so far).
- [ ] Nadav packs a real trip with FitMe and does the debrief (the goal).

## Phase 4: Learning and insights

- [x] Tune affinity learning: learned points added on top of the style score (up to 8), color-family pairings, a
  stronger dislike, and "Forget what FitMe learned".
- [x] Insights (Closet → Insights): looks per piece, hard-to-style pieces, workhorses, resting pieces (never or not
  lately worn), and the best next buy from a catalog of menswear staples, counted by new outfits.
  - [x] Coming back from a piece keeps the page and its place: the same closet isn't analyzed again (Nadav's
    recording, 2026-12-04).
- [x] Saved favorite outfits (shipped in Phase 2).
- [x] A photo of you in what you wore: kept with the wear, and shown beside the flat-lay as a second page wherever
  the outfit comes up again (Nadav, 2026-12-04). Private, on the device; not the social plan's S6.
- [x] Check before you buy (Nadav, 2026-12-04): photograph a piece in a shop and see what it does for the closet,
  then add it with Bought it.
  - [ ] Nadav tries it in a shop.
- [x] Stylist chat (Nadav, 2026-12-04): a conversation that builds outfits from the closet and comments on a photo
  of what you're wearing. Plan: [CHAT_PLAN.md](CHAT_PLAN.md).
  - [x] Deploy the staging proxy with the `chat` feature (2026-12-04, on Nadav's "Try").
  - [ ] Deploy the production proxy, with the release that carries the chat: Nadav's go-ahead.
  - [x] First try against the real model, in the Simulator (2026-12-04): outfits, a follow-up and a photo all
    answered; one answer in five couldn't be read.
  - [x] Hebrew (right-to-left text) on the right, shorter replies and card lines, and a log that says why an
    answer couldn't be read (2026-12-04).
  - [x] From Nadav's first try on his phone (2026-12-04): the keyboard can be put down and no longer hides the
    answer; an opinion on a photo is words only; nothing assumed that the photo doesn't show.
  - [ ] Find out why an answer couldn't be read, the next time one can't.
  - [ ] Nadav tries it on FitMe β with his own closet and a real photo.
- [x] Calendar hints on Today: today's events suggest an occasion ("Dinner with Dana" → Date), on device.
- [x] Calendar hints in the trip wizard (2026-11-14): new days get the occasions their events call for, once Today
  was given calendar access.
- [x] Style engine review (2026-12-02): reactions tilt the feed instead of taking it over, ✕ hides an outfit for
  good, no denim head to toe, and outfits rated in words ("Great match") instead of a compressed percentage.
- [x] Shoe variety across days and on one screen, and reactions that fade with time (2026-12-02).
- [ ] Nadav checks insights and learning on his own closet.

## Phase 5: Virtual try-on (optional)

- [x] Evaluate try-on APIs for cost, latency and accuracy (2026-12-16): Nano Banana 3, against Nano Banana 2.1 and
  FASHN Try-On Max.
- [x] "See it on me" on the outfit screen, in FitMe β only, behind its own permission (2026-12-17).
- [ ] A real try-on from the app on Nadav's phone.
- [ ] Nadav's go-ahead for production: deploy with try-on on, age rating, Google data logging off, billing.

## Phase 6: Going public (started 2026-11-14)

Nadav chose a public App Store launch, with Claude paid by him within per-user limits. The milestones are in
[LAUNCH_PLAN.md](LAUNCH_PLAN.md): Claude through a proxy, privacy and consent, a first run for strangers, store
presence, an external TestFlight beta, then 1.0.

## Accessories (started 2026-12-03)

More kinds of clothing, in two steps: [ACCESSORIES_PLAN.md](ACCESSORIES_PLAN.md).

- [x] Step 1: bags, hats, scarves and belts finish an outfit, and trips pack them
- [ ] Step 1, on a real phone: photograph and tag a bag, a belt, a hat and a scarf
- [x] Demo closet photos for the 8 extras
- [x] Step 2: watches and jewelry finish an outfit, by occasion and metal, and trips pack them (2026-12-03)
- [ ] Step 2, on a real phone: photograph a watch and a chain; check the cut-out and the metal the tagger gives
- [x] Demo closet photos for three watches and two pieces of jewelry
- [ ] More than one piece of jewelry in an outfit; a leather strap that follows the shoes
- [ ] Sunglasses, gloves, ties

## Your style (built 2026-12-03)

See and personalize what FitMe thinks you like: [STYLE_PLAN.md](STYLE_PLAN.md). Version 1 is built; it has not been
tried on a phone.

- [x] 1. Engine: stated colors and styles that reorder outfits, forgetting one pairing, bringing a hidden outfit back
- [x] 2. The Your style screen: what you told FitMe (then from Settings, Insights and a card on Today; now from
      Settings only, see below)
- [x] 3. What FitMe learned (with your outfits in those colors) and hidden outfits
- [x] 4. Asking for taste: a step in onboarding (first a card on Today; Nadav chose onboarding, 2026-12-03)
- [x] Real fit: the tagger is told what each fit looks like, and the item editor shows Fit as four buttons
- [x] Fit in Your style ("fitted or relaxed"), with a list for setting each piece's fit (2026-12-03)
- [ ] Fit on a real closet: set the fit of your own pieces and judge the order
- [x] One way in: Settings only; the link under Closet → Insights removed (Nadav, 2026-12-04)
- [x] The editor redone after Nadav's beta ("don't like all those buttons", 2026-12-04): a color palette, styles
      behind one row with what each means, fit as one choice of three, no counts
- [x] Nadav's answers to the open questions in the plan (2026-12-03; "strength" is still open)

## UX review (2026-12-03)

Every screen checked by Claude in the Simulator and by Codex from screenshots and code: [UX_REVIEW.md](UX_REVIEW.md).

- [x] Quick fixes: location asked only on a tap, an outfit on screen when Today opens, onboarding progress and
      Back, the color switch, review-list wording, trips with an empty closet, plainer words
- [ ] Nadav decides on the proposals in the review. The first, an outfit before the setup, he set aside
      ("not now", 2026-12-03); the other seven are open
- [ ] Watch three new testers go through the first five minutes

## App icon (2026-12-04)

- [x] A new icon with more pop: a bold hanger with a head for a hook, on warm orange, with dark and tinted
      appearances; staging solid on blue with a β; the logo on the welcome screen (first a checked tee; Nadav
      chose the hanger the same day)
- [ ] Nadav looks at it on his own home screen (FitMe β), in light, dark and tinted

## Four changes from Nadav (2026-12-08)

- [x] A fleece looser than the jacket over it counts against an outfit in the order (a loose shirt under a
      jacket is left alone; a trip's bag is chosen as before)
- [x] A line on an outfit whose layer is cut looser than its jacket (Today, trip days, "New in your bag")
- [x] Celsius or Fahrenheit, chosen in Settings (follows the phone until picked)
- [x] Several photos in one chat message (up to four)
- [x] The same closet in FitMe β as in FitForMe: an export file, shown in FitForMe only on TestFlight installs,
      and an import in FitMe β

## Women's closets (2026-12-09)

Nadav: "Support women first", before the App Store submission.

- [x] Men's, Women's or Both: asked on a first run, kept in Your style, nil until chosen (behaves as men's)
- [x] Dress codes by wardrobe: formal without a jacket, skirts at work, skirt vs. trousers in "one like it"
- [x] Women's staples in Insights and Check before you buy (no photos yet)
- [x] Stylist, chat, tagging and Find online follow the choice
- [x] Twenty generated photos through real tagging and studio photos, then the engine (2026-12-09)
- [x] The same twenty added in the app: closet, Today, stylist picks, Find online, Insights (2026-12-09)
- [x] A women's closet sees a women's cut of the shared oxford shirt, jeans, chelsea boots, blazer and overcoat
  (2026-12-09)
- [ ] A real woman's closet in the app: a week of Today, a packed trip
- [ ] Tights and bare legs in the cold
- [x] Photos for the ten women's staples (2026-12-09)
- [ ] A women's cut of the brown loafers, if they look wrong on a women's closet
- [ ] A women's demo closet and store screenshots
- [ ] More than one piece of jewelry, belts on dresses

## After 1.0: Nadav's first three (2026-12-10)

From his own first run of the App Store app.

- [x] An example on "Add your first clothes": a photo on a bed and the studio photo made of it, with three tips
- [x] A piece added before its studio photo is ready still gets it (checked), and the review screen says so
- [x] One "AI and privacy" row in Settings; one screen explains AI, on from the start, with "Continue without AI"
- [x] Released as 1.0.1 (tagged 2026-12-10, after Nadav tried it on FitMe β: "Worked, deploy 1.0.1")
- [x] 1.0.1 held (Nadav, 2026-12-10): it ships as 1.0.2 with the clearer note and more bug fixes
- [x] The proxy keeps a record of each studio photo request; it showed a phone at its monthly limit (2026-12-10)
- [x] The note under a piece says why its studio photo failed (on `main`; not in 1.0.1)
- [x] The monthly studio limit is 300 a phone (deployed 2026-12-10); rejected drawings still count
- [x] A drawing isn't lost when the app is left or closed while it's made: it finishes in the background, or is
      sent again at the next launch (app side; on `main`)
- [x] The server holds a drawing the phone didn't confirm, 24 hours: proxy half, on staging only
- [x] The hold's proxy half on production (2026-12-10)
- [x] The app half of the hold (attempt id, receipt, asking again); in the β build, not in an App Store release
- [x] A piece's colors from its studio photo (the brown jacket filed under blue: worn photos mix in other clothes)
- [ ] Colors for worn pieces without a studio photo, and shoes seen from above: ask Claude for them at tagging
- [x] Usage totals (Nadav: "Totals only"): per-day counts in the proxy, `make usage` prints them; on staging
- [x] Usage totals on production (2026-12-10); the first real numbers still to be read with `make usage`
- [x] Tagging limit 500 a month per phone on production (2026-12-10)
- [x] A faster pipeline: β upload alongside the tests (superseded 2026-12-14: β waits for them), no run for
      docs-only pushes, newer pushes replace older runs
- [ ] The app's tests on GitHub's Mac: boot the simulator in its own step first (8 of the 21 to 25 minutes are a
      connection timeout to it, and run 182 died of it); then look at the 10-minute build from nothing. Booting
      early is on trial since 2026-12-14 (run 190 inconclusive)
- [x] β waits for the checks: a build whose tests fail never reaches TestFlight (2026-12-14)
- [ ] The bug fixes Nadav sends next
- [x] 1.0.2 cut (tagged 2026-12-10, after Nadav tried β build 183: "It worked", "release")
- [x] 1.0.2 approved and uploaded (Release build 185, 2026-12-10)
- [x] 1.0.2 submitted for review (Nadav, 2026-12-10)
- [x] 1.0.2 through App Review and live (the store showed 1.0.2, released 2026-12-11)
- [x] "Apple couldn't verify this iPhone" in a batch: one signature at a time, retries, a lost key replaced
      (2026-12-12; on `main` and in β)
- [ ] Confirm that fix on an iPhone (a batch of eight or more photos), then 1.0.3 if Nadav asks
- [x] An Instagram ad: planned with Codex and a first cut built in `marketing/ad/` (2026-12-10)
- [x] The ad: the story rewritten after Nadav's view, the sound's ending fixed, Apple's badge on the end card
      (2026-12-12)
- [ ] The ad, before it runs: the music, 1440x2560, a look on an iPhone in Reels and Stories; then a women's
      version and the travel ad

## Phase 7: FitMe Social (planned 2026-12-03, on hold)

A network for fits where anyone can make a shared look from their own closet. Plan, decisions and open questions:
[SOCIAL_PLAN.md](SOCIAL_PLAN.md). Nothing is built yet. **On hold** until FitMe has users; the current app and its
first users come first.

- [ ] S1: Make it mine (`LookMatcher`, bundled looks, no server)
- [ ] S2: Accounts and audience (Sign in with Apple, public / private profiles, follow, block)
- [ ] S3: Posting, invite-only (collage posts, feed, report, moderation)
- [ ] S4: Public pages and discovery
- [ ] S5: Capsules ("Pack my trip like this")
- [ ] S6: Worn photos
