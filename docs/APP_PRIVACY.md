# App Privacy answers (App Store Connect)

What to enter under App Store Connect → FitForMe → App Privacy. Keep this in sync with
[`FitMe/PrivacyInfo.xcprivacy`](../FitMe/PrivacyInfo.xcprivacy) and [`site/privacy.html`](../site/privacy.html).

**Privacy policy URL:** https://nadav-krashin-org.github.io/fitme/privacy.html
**Support URL:** https://nadav-krashin-org.github.io/fitme/support.html

**Do you or your third-party partners collect data from this app?** Yes. "Collect" means it leaves the device and
is kept longer than needed to answer the request. Anthropic (Claude), Google (studio photos) and the proxy's usage
counts qualify.

| Data type (Apple's name) | Collected because | Linked to the user? | Used for tracking? | Purpose |
|---|---|---|---|---|
| Photos or Videos | clothing photos sent to Anthropic for tagging, including a shop photo checked with "Check before you buy" whether or not it's bought (only after the user allows Claude); photos the user attaches in the stylist chat, up to four with one message, all sent again when a failed message is retried, which may show them (only after they allow the chat); the photo of each new piece, cut out or cropped around it, sent to Google to be redrawn as a studio photo, and sent with that studio photo to Anthropic to check it's the same piece (only after they allow studio photos); the studio photo itself, held by the proxy for up to 24 hours when the phone didn't confirm it arrived; for try-on (only after the user allows it, FitMe β until Nadav says otherwise), a photo of the user, face and body, sent with the outfit's piece photos to Google to draw them wearing it and with Google's picture to Anthropic to check it, and that picture held up to 24 hours when undelivered | No | No | App Functionality |
| Other User Content | descriptions of clothes, occasions and shop pages sent to Anthropic; what the user writes in the stylist chat; a new piece's name and kind, sent to Google with its photo | No | No | App Functionality |
| Coarse Location | location rounded to ~1 km, sent to Open-Meteo for the weather | No | No | App Functionality |
| Device ID | the App Attest key ID (or install ID) the proxy counts monthly AI use against, with the last UTC day it used the AI | No | No | App Functionality |
| Other Diagnostic Data | the proxy's record of each studio photo request, kept 7 days in Cloudflare Workers Logs: the time, the kind of piece, the background and neckline asked for, timings, and the check's verdict as fixed codes; never the photo, the name or the device's key; and the same kind of record for each try-on (the time, how many pieces and their roles, timings, the check's codes), never a photo or picture | No | No | App Functionality |

**Not collected:** contact info, health, financial info, precise location, contacts, browsing history (Find online's
browser doesn't report pages to FitMe), search history, identifiers linked to an account, purchases, usage data,
crash and performance data (crash reports reach the developer only through Apple, if the user shares them with
developers), and
calendar data (read on the device only), and photos of the user in an outfit they wore (kept on the device with
the wear; no request carries them).

**The stylist chat (2026-12-04)** sends more than the other AI features: the user's own words, and photos that may
show them. Both data types were already declared, so the answers above keep their rows; the reasons are extended.
The chat has its own permission (`ChatConsentView`), asked before the first message, also from people who already
allowed Claude.

**Studio photos (2026-12-04)** send new pieces' photos to a second company, Google (Gemini, through FitMe's proxy,
with `store: false`). The data types were already declared; the reasons are extended. Studio photos have their own
permission (`StudioConsentView`), asked the first time photos are added, whatever the answer about Claude, and a
switch in Settings → AI, which needs Claude on (Claude finds the piece in the photo); every studio request is refused
until both are allowed, checked right before it's sent (`ProxyStudio`). A new piece's photo is sent when it's added,
and again only when the owner taps "Make a studio photo" on that piece; "Check before you buy" photos and pieces added
before studio photos are never sent (they have nothing to draw from).

**Studio check (2026-12-05)**: the proxy also sends the same area around the piece, and Google's studio photo of it,
to Anthropic (Claude), which says whether the studio photo shows the same piece. No new data type or recipient
category: Anthropic already receives clothing photos, and the studio permission plus "Use Claude" both cover it.

**Faces in a cropped upload (2026-12-07)**: a piece that's worn, or lies on something, is sent as a crop of the photo
around it, not a cutout, so the crop can show part of the wearer. The phone runs Vision's face detector on the exact
crop first and sends it only when the detector answered and found no face; otherwise the piece gets no studio photo.
A crop saved before this check is checked again before any later send. It's a veto, not a guarantee: a very small or
turned-away face can be missed, and a body without a face is still sent (Nadav approved that). Pieces waiting in the
inbox are also sent when the owner turns studio photos on in Settings. `site/privacy.html` says both. No change to
the declared data types: photos that may show the user were already declared for the chat.

**Tracking:** none. No third-party SDKs, no ads, no data brokers.

## Related settings

- **Encryption:** `ITSAppUsesNonExemptEncryption = NO` (HTTPS only), already in `FitMe/Info.plist`.
- **AI consent (guideline 5.1.2(i)):** one screen on first launch, "FitMe uses AI" (`AIExplanationView`), says what
  goes to Claude and to Google before anything is sent. "Continue" allows all of it; "Continue without AI" allows
  none. Every Claude request is refused until the user allows it (`ConsentGatedAccess`); Settings → AI and privacy
  turns all of it, the chat alone or studio photos alone, on and off. (1.0.0 asked on three separate screens.)
- **Age rating:** answer the questionnaire with no objectionable content, and "unrestricted web access: yes" for
  Find online's browser. FitMe has no user-to-user chat and publishes nothing a user writes; its stylist chat is
  one person and an AI talking about clothes. How to answer for that is in
  [store/APP_STORE_LISTING.md](store/APP_STORE_LISTING.md) under "Age rating".

**Studio record (2026-12-10)**: Nadav asked for studio photo failures to be logged in the proxy "so you can analyze
what happened". The proxy writes one record per studio request (`StudioRecord` in `server/claude-proxy/src/handler.ts`)
and Workers Logs keeps it for 7 days, with Cloudflare's automatic per-request log off (that one would store headers
and the caller's IP). This is a new data type for App Privacy, **Other Diagnostic Data**, not linked and not used for
tracking: add the row above in App Store Connect once the proxy with the record is on production. The app's
`PrivacyInfo.xcprivacy` gets the same type with the next app release.

**Sent again without a tap (2026-12-10)**: a piece's photo used to go again only on a tap. Now the app also asks
again by itself for a studio photo that didn't arrive: after a dropped connection, while the proxy says it is still
being made (every 5 seconds, up to 4 minutes), and at each launch while the piece is still waiting
(`StudioPhotoMaker.ask`, `lostJobs`). Each ask carries the same crop and the try's attempt id, under the same two
permissions checked right before the send. The proxy forwards the crop to Google and Anthropic only when it has no
drawing for that attempt; otherwise it answers from what it made. One automatic replacement attempt is made when the
proxy says an attempt is gone. `site/privacy.html` says so. No change to the declared data types or to the App Store
Connect answers: the same photo goes to the same recipients.

**Daily usage totals (2026-12-10)**: Nadav asked to see how much the AI is used and what it costs, and chose
totals over a per-phone report. The proxy keeps, per UTC day and for 90 days, counts across every device: phones
that used the AI and how many were new, requests per feature, Claude's tokens per feature and model, studio images,
and held photos picked up (`totals.ts`). Nothing in them names a device. To count a phone once a day, each device's
own record gains the last day it used the AI (`seenDay`); the totals get only "one phone, new or not". An hourly
cron copies the totals to Workers KV (`STATS`), read by `make usage` with the owner's wrangler sign-in; there is no
endpoint. `site/privacy.html` says so. By this session's reading the App Store Connect answers don't change: the
Device ID row already covers the per-device record, and aggregate counts aren't linked to a user.

**Held studio photos (2026-12-10)**: Nadav asked to "hold their images only if it failed reaching the phone", for
"24 hours". When the phone sends no receipt within 20 seconds of the reply (or had disconnected before it), the
proxy stores the reply (the studio photo and the check's verdict, never the user's photo) in Workers KV, which
deletes it by itself after 24 hours; the phone's receipt deletes it sooner. It is stored under a hash of the device's
key and the attempt's UUID, and only a request signed by that device for that attempt gets it. The device's ledger
keeps a marker per attempt for 7 days (the UUID, a state, a SHA-256 of the request while it's open): no image.
- **"Linked to the user?" stays No**, looked at again for this: the held photo can be found by the device's key, but
  that key is random, made by App Attest, and tied to no name, Apple ID or other data, as for the usage counts.
- **No new data type**, and no change in App Store Connect: the photo row's reason is longer, the answers the same.
  `PrivacyInfo.xcprivacy` is unchanged.
- **Not known:** whether Cloudflare can restore a KV value after it expired or was deleted. Its docs don't say. The
  drawing is kept out of the Durable Object's storage on purpose, which can be restored for 30 days.

**Try-on (2026-12-17)**: Nadav approved virtual try-on (`docs/TRYON_PLAN.md`, "Yes, build with that"). The user keeps
one photo of themselves, face and whole body, on the phone (Application Support, complete file protection, excluded
from backup); each try-on sends it, with the outfit's piece photos, through the proxy to Google (Gemini, `store:
false`) and, with Google's picture, to Anthropic for the check. It has its own permission (`TryOnConsentView`), never
turned on by the AI explanation, and needs Claude on.
- **No new data type** by this reading: the photo isn't used to identify anyone, and face detection stays on the
  phone. The photo row's reason and the diagnostic row's reason grow (above). `PrivacyInfo.xcprivacy` already
  declares both types.
- **"Linked to the user?" stays No**, looked at again for a picture of a face held up to 24 hours: it's found only by
  the random App Attest key, as for held studio photos. Nadav's to confirm.
- **Before try-on leaves FitMe β:** Nadav checks FitMe's age rating in App Store Connect (Google's Gemini API terms,
  effective 2026-03-23, bar apps "likely to be accessed by" under-18s; that already applies to studio photos), and
  confirms the Google project is on billing (paid terms: no training on requests) and that its **data logging** is
  off. Google's data logging page (checked 2026-12-17) says logging is on by default for Interactions API calls and
  for projects made on or after 2026-10-26, kept up to 55 days in the project, and turned off on AI Studio's Logs
  page. Whether `store: false` also stops it isn't said there; the studio photos path has the same question.
- `site/privacy.html` has the try-on section and "FitMe is for adults 18 and over" (was "not directed at children
  under 13"). Providers' terms re-checked 2026-12-17: Google keeps abuse-monitoring logs 55 days, authorized staff may
  review flagged content, trained on only for policy enforcement; Anthropic deletes API inputs and outputs within 30
  days by default, up to 2 years if flagged under its Usage Policy, and doesn't train on them (Commercial Terms).
