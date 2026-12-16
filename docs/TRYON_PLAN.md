# Virtual try-on: plan

Nadav's request (2026-12-16): after the try-on test he chose "Nano Banana 3". This is the plan for the first
version, "See it on me": a picture of you wearing an outfit from your closet.

**Status: plan only.** Nothing is built until Nadav has read this and said yes. Status and what was verified go in
[HANDOFF.md](HANDOFF.md), decisions in [DECISIONS.md](DECISIONS.md).

## What the test showed

The research and the test ran outside the repo; no photo from it is here. In short:

- Nano Banana 3 (`gemini-nano-banana-3`) dressed a full-body photo in a whole outfit in one call: tops, layers,
  bottoms and shoes. Prints, logos, plaid and stripes stayed right, and so did the shoe models. That held on 28 of 28
  try-ons, about 12.5 s each, about $0.05 each.
- It kept the face and expression on 10 of 10 indoor try-ons, given a firm face line in the prompt. Nano Banana 2.1
  changed a closed-mouth smile into a grin on half of them.
- Imperfect photos still worked: a mirror selfie, crossed legs, feet cut off, running in a crowd. So the phone's
  checks can be lenient: one person, a visible face, most of the body.
- Its one fault: on a photo with the feet cut off, it widened the picture and redrew the background (a bridge).
  The old prompt asked for that ("widen the view if his feet are cut off"). The new prompt asks for the opposite.
- It removed a bag strap and a race bib when asked to, and added nothing else of note.

## What it is

- **"See it on me"** on an outfit's detail screen (`OutfitDetailView`), which every outfit opens into: Today,
  Saved, a trip day and the chat. One tap, about 15 seconds, one picture of you in that outfit.
- **Your photo** is taken once, in Settings or on the first tap, and kept on the phone. You can replace or delete
  it at any time.
- **FitMe β only at first.** The button shows only where `AppEnvironment` says try-on is offered (staging). The App
  Store app gets it only after Nadav has used it on his phone and says so.

## How one try-on works

```
tap See it on me
  -> no photo of you yet: the photo screen; no try-on permission yet: the permission screen
  -> the phone gathers the outfit's pieces, each with its role (under top, top, layer, outer layer, bottom, shoes,
     or the kind of extra): each piece's studio photo, or its own cutout when it has none
  -> POST /v1/tryon { person, pieces: [{ image, role }], attempt, check: true }
  -> proxy: the device's monthly try-ons and one of today's try-ons are taken, then Google draws (60 s at most)
  -> proxy: Claude checks the picture against your photo and the pieces (fixed codes, see below)
  -> the phone shows the picture, or says plainly why there is none
  -> POST /v1/tryon/received { attempt }: the proxy may drop its copy
```

### The proxy (`server/claude-proxy`)

A new route beside studio photos, built from the same parts. Studio photos don't change.

- **`POST /v1/tryon`** and **`POST /v1/tryon/received`**, in a new `tryon.ts` (validation, prompt, Google request)
  and `handler.ts` (routing, allowance, hold, record).
- **Off on production until Nadav says so:** a `TRYON_ENABLED` variable, "true" on staging and "false" on
  production, and both routes answer 404 while it's false. Hiding the button isn't enough: anyone can call the
  route.
- **Attempts by kind.** The attempt, hold and receipt code (`attempt.ts`, `device.ts`, `worker.ts`) is reused with
  a kind the proxy sets by route, never the app: markers, claims, receipt waiters, the receipt and the hold's key
  are all looked up by kind and attempt, so a try-on receipt can't settle or delete a studio photo's, and the other
  way round. Studio markers and hold keys keep their current form, so studio photos in flight when this deploys
  aren't lost.
- **Model:** a new variable, `TRYON_MODEL = "gemini-nano-banana-3"`, on both environments. `STUDIO_MODEL` stays
  2.1 (studio photos weren't tested on 3).
- **What the app may send.** Nothing free-form:
  - `person`: one JPEG, upright, portrait, 1,000 to 1,536 pixels on its long side (the photo screen refuses a
    smaller one);
  - `pieces`: 1 to 10, each a JPEG at most 1024 pixels, with its role from a fixed list: `underTop`, `top`,
    `onePiece`, `layer`, `outerLayer`, `bottom`, `shoes`, or an extra's kind (`bag`, `hat`, `scarf`, `belt`,
    `watch`, `jewelry`, `accessory`). No names: a piece's name can be edited, so it's text from the user, and the
    images carry what the drawing needs. Six clothes and four extras is the most an outfit holds today; the phone
    refuses to send more and says so;
  - `attempt` (UUID) and `check` (must be true: a try-on is never shown unchecked);
  - unknown fields are refused, as in `validateStudio`.
  - Body limit: a new `maxTryOnBytes` of 4 MB, read with a bounded read before anything else (today the body is
    read whole, then measured). Each image's first bytes must say JPEG. Studio's 2 MB limit is unchanged. The
    phone keeps each request within it: the photo at 1536 pixels, pieces at 768, quality lowered if needed.
- **The prompt is fixed in the proxy**, built from the test's prompt:
  - image 1 is the person; image n is each piece, named by its role in fixed words ("the top, worn under the
    other top", "the outer layer, worn open over everything"), so layering comes from the roles, not from the order
    the screen lists them in (`OutfitDetailView.wearingOrder` puts the outer of two tops first);
  - "Keep his face exactly as in image 1: the same expression, …" from the test, written for any person ("their");
  - **new, for the background:** "Keep the background, the light and the framing exactly as in image 1. Don't
    widen, crop, move or redraw any part of the background. If the feet are outside image 1, draw the shoes only
    as far as the picture goes." This replaces the test's "widen the view";
  - keep the person's own watch and jewellery unless the outfit has a watch or jewellery, which replaces them;
    remove a bag or strap unless the outfit has a bag; add no clothing that isn't listed; every piece exactly as in
    its image (color, pattern, print, logo, shape).
- **Google request:** `response_format` JPEG, `image_size` "1K", `store: false`, and the aspect ratio nearest the
  photo's among Google's portrait ratios (3:4 for an iPhone photo, 9:16 for a screenshot-shaped one), so the
  picture is framed as the photo is and nothing has to be cropped or added. The phone sends the photo uncropped.
- **The Claude check** (a new `tryonJudge` in `judge.ts`, same model and low effort as the studio check):
  - It gets your photo, the picture and the pieces (up to 12 images), and answers `{ problems }` with fixed codes:
    `different_person`, `face_changed`, `body_changed`, `piece_missing`, `piece_wrong`, `extra_clothing`,
    `background_changed`, `not_a_try_on`. There is no separate yes or no to contradict the codes.
  - **The proxy decides, not the phone:** blocking codes are `different_person`, `piece_missing`, `piece_wrong` and
    `not_a_try_on`. With any of them, or no verdict (timeout, refusal, cut short), the reply carries no picture and
    nothing is held. The others are logged and the picture is shown in version one; the staging runs decide whether
    any of them should block. (Studio photos send the drawing even when the check rejects it; try-on doesn't.)
  - **Claude's daily token budget** is checked for the check's share before Google is asked, so a picture isn't
    paid for and then left unchecked because other features used up the day. The estimate for a failed check grows
    with the images (about 1,000 tokens an image), not studio's fixed 3,500.
- **Allowance and caps:**
  - a new `"tryon"` key in `ALLOWANCE`: **30 a month** per phone (staging and production), and in
    `UNATTESTED_ALLOWANCE` on staging, 30, for the Simulator;
  - a new **`DAILY_TRYON_CAP`** across every phone, with its own counter in the daily ledger (studio's `images`
    count stays studio's), so try-ons can't use up studio photos: **40 a day on staging, 100 on production**;
  - a try-on counts when Google is asked, taken in the same serialized step that starts the attempt (as studio's
    is), so asking again for the same attempt isn't charged twice; it's given back when Google answers without a
    picture or fails. A picture the check rejects still counts: it was paid for.
  - a use given back goes back to the month and the day it was taken from, not the current one (a try-on started a
    minute before midnight UTC). Studio photos have the same gap today; the fix covers both.
- **Held picture:** the finished picture, never your photo, is held under the existing 24-hour rule when the phone
  doesn't confirm it arrived, so asking again doesn't draw it twice.
- **Record:** one `tryon` record per request in Workers Logs, like `StudioRecord`: timings, the piece count and
  categories, the outcome and the check's codes. Never an image, a name, or the device's key.
- **Usage totals:** try-ons, their images and their checks' tokens counted apart from studio photos in `totals.ts`,
  and `make usage` prices them apart (Nano Banana 3 at its own price). Days counted before this are read as
  studio's.

### The app

**Your photo (`BodyPhoto`)**

- One JPEG in Application Support, `NSFileProtectionComplete`, excluded from iCloud backup. Not in SwiftData and not
  in the closet export (`.fitmecloset`).
- Stored and sent as the pixels only: drawn into a new upright JPEG at most 1,536 pixels on the long side, so
  location and every other photo field are dropped.
- **Delete my photo** (in Settings and on the photo screen) removes it and every try-on picture kept on the phone.
  A try-on still on its way is dropped when it arrives: each request carries the photo's revision, and a reply for
  an old or deleted photo is never kept. A picture the proxy is holding for this phone (at most 24 hours) can't be
  reached from the phone without the attempt; it expires by itself, and the privacy page says so.
- All of it (photo, kept pictures, any try-on waiting to be sent) lives outside the SwiftData store, so the closet
  export, which copies the store and its files, never includes it.

**The photo screen** (from the research's "Taking your photo", trimmed by what the test showed)

- One short screen before the camera, with two drawn examples (no real people): head to feet, facing the camera,
  only you, plain clothes, nothing in your hands, a plain wall, even light.
- Take a photo (the existing camera, with a 3-second timer so the phone can be propped up) or choose one from the
  library. Both go through the same checks, run on the phone with Vision after the shot:

| Check | How | If it fails |
|---|---|---|
| One person | `VNDetectHumanRectanglesRequest` finds exactly one | Retake |
| Face visible | `VNDetectFaceRectanglesRequest` finds exactly one face | Retake |
| Most of the body | body pose finds the nose, both shoulders and both hips | Retake: "Step back so more of you shows." |
| Big enough | at least 1,000 pixels on the long side, portrait | Retake |
| Feet in the photo | body pose finds both ankles | Warning: "Your feet are cut off: the shoes will be guessed." |
| Sharp | a blur measure | Warning |
| Facing the camera | shoulders level, both visible | Warning |

  Warnings let you go on. A live camera with a body outline is left for later: the test says checks after the shot
  are enough.
- The checks are a pure function of Vision's findings (`BodyPhotoCheck`), so they're tested without photos of
  people in the repo. Vision runs on the CPU in the Simulator (DECISIONS, 2026-12-07).

**The face rule.** FitMe never sends a crop with a face for a studio photo (DECISIONS, 2026-12-07). That stays.
Try-on is a separate path that sends only your own photo, taken or chosen for this, under its own permission.

**See it on me**

- On `OutfitDetailView`, under the pieces. Hidden when try-on isn't offered (`AppEnvironment`).
- Pieces sent: every piece of the outfit, in wearing order, extras included. A piece with no photo at all stops the
  button with "Add a photo of the <piece> first".
- While waiting: "Dressing you… about 15 seconds". The attempt and the asking again work as studio photos'
  `StudioAttempt` does, so a closed app or a dropped connection doesn't pay twice.
- The picture opens full screen, with "N of 30 left this month" and **Try again** (counts again). A picture picked
  up from the hold comes with the remaining count too.
- **Asking again:** only while you're waiting on that screen, after a dropped connection or "still being made",
  with the same attempt and the same inputs, kept on the phone until the reply is stored. Nothing is sent in the
  background or at the next launch: a try-on lost when the app was closed is lost. "Gone" from the proxy says
  "Couldn't make it this time" with Try again.
- **Kept:** the last picture per outfit, on the phone with the same file protection, so opening the outfit again
  shows it without a new try-on. Keyed by the outfit's exact pieces (`compositionID`, which counts extras), each
  piece's photo revision and your photo's revision, so a changed photo shows a fresh button rather than an old
  picture. Deleted with your photo, and when your photo is replaced.

**What a failure says**

| What happened | What it says |
|---|---|
| The check rejected it | "That one didn't come out right." Try again |
| No picture, or the check had no answer | "Couldn't make it this time." Try again; the try-on isn't counted when Google drew nothing |
| Month's 30 used | "You've used this month's 30 try-ons. More on <date>." |
| Today's cap across FitMe | "Try-on is busy today. Try again tomorrow." |
| No connection | "No connection." Try again |
| AI paused, or Claude or try-on off | The same as other AI features, with Open Settings |

### Consent and privacy

Chat photos may already show the user. Try-on is different: a photo taken for the purpose, face and whole body,
kept and sent again with every try-on, to two companies.

- **Its own permission**, `TryOnConsentView`, asked on the first See it on me or when adding your photo, and
  shown again before Settings' switch turns it on. Never turned on by the AI explanation's Continue, unlike the chat
  and studio photos: it stays out of `isAnyFeatureUnasked` and `answerUnasked`. This is a deliberate exception to
  the 2026-12-10 decision that one explanation turns everything on, and goes in DECISIONS as one. Stored under its
  own key, like `studioConsentWithCheck`. Every try-on needs Claude on (Claude checks it) and this yes, checked
  after signing and again on any re-sign (`SignedRequest.mayPost`), like `studioMaySend`.
- **What it says** (wording for Nadav to approve):
  - use a photo of yourself only, and you must be 18 or older (the phone can check there's one person, not who or
    how old);
  - your photo, face and body, and the outfit's photos go through FitMe's server to Google's Gemini, which draws
    the picture, and to Anthropic's Claude, which checks it;
  - Google keeps requests and pictures for up to 55 days to detect abuse, where its authorized staff may look at
    flagged ones, and uses them for no other AI training than its abuse checks; Anthropic keeps API requests for up
    to 30 days under its standard terms (both to be checked again against their pages when privacy.html is written);
  - FitMe's server never keeps your photo. It keeps the finished picture only when your iPhone didn't confirm it
    arrived, for up to 24 hours, so it isn't made twice;
  - your photo stays on your iPhone until you delete it.
- **A switch in Settings → AI and privacy**, "Try-on", with Delete my photo under it. Turning it off stops sending;
  the photo is deleted only by Delete my photo.
- **App Privacy:** the "Photos or Videos" row's reason grows: a photo of the user, face and body, sent to Google to
  be drawn in an outfit and to Anthropic to check it, and the picture held up to 24 hours when undelivered. No new
  data type by this reading: the photo isn't used to identify anyone, and face detection stays on the phone. "Linked
  to the user" stays No by the reasoning already used for held studio photos (the hold's key is a hash of a random
  App Attest key tied to no account), looked at again for a picture of a face, and Nadav's to confirm. The diagnostic
  row's reason grows by the try-on record. `docs/APP_PRIVACY.md`, `PrivacyInfo.xcprivacy`, `site/privacy.html` and
  the App Store Connect answers change together.
- **privacy.html:** a new section, "Try-on, by Google (only if you turn it on)", saying the above, how to delete,
  and what deleting can't reach (the providers' copies, a held picture until it expires). The existing promises
  stay exactly as they are: the photo kept with a worn outfit is never sent, and a studio crop with a face isn't.
- **Under 18:** Google's Gemini API terms (effective 2026-03-23, "Age Requirements") say the API may not be used in
  an app "directed towards or likely to be accessed by individuals under the age of 18". That already applies to
  studio photos, today. A line in the permission doesn't settle who can reach the app. Before try-on reaches the
  App Store:
  - Nadav checks FitMe's actual age rating in App Store Connect. Find online's unrestricted browser puts it in
    Apple's top tier by our reading of Apple's page; his eyes on the rating decide.
  - privacy.html's "Children" section changes from "not directed at children under 13" to "for adults 18 and over".
  - The try-on permission says 18 or older.
  - Google's paid terms (no training on requests) need the key's project to be on billing. It is, as studio photos
    and the test were billed; Nadav confirms it in Google's console.
- **Someone else's photo:** Google's policy forbids non-consensual intimate imagery and using personal data or
  biometrics without required consent. The phone can't tell whose photo it is: a one-person photo of someone else
  passes every check. What stands against misuse: the prompt is fixed and takes no text from the user, it dresses the
  person only in listed pieces from the closet, the permission says to use your own photo, the photo can be changed
  only by taking or choosing a new one in the photo screen, and Google's own safety filters still apply. The app has
  no swimwear or underwear category; a closet piece tagged as a top or bottom goes through like any other.

## Cost

- About $0.05 for the picture (Nano Banana 3 at 1K) plus about $0.03 to $0.05 for Claude's check (your photo, the
  picture and up to 10 pieces). About **$0.08 to $0.10 a try-on**, to be measured on staging.
- At 30 a month, at most about $3 a phone a month. Production's daily cap of 100 bounds a day at about $10;
  staging's 40, about $4.

## Tests

**Proxy (Vitest, like `studio.test.ts`)**

- Validation: every field, the piece limits, an unknown role, a non-JPEG image, a body over the limit (refused
  before it's read whole), an unknown field, a `name` field refused, a missing attempt, `check: false` refused.
- Both routes answer 404 with `TRYON_ENABLED` false.
- The prompt: has the face line and the background line, a line per piece by role (an under top and a top in
  either order give the same layering), never the test's "widen" line, and no text from the request at all.
- The Google request: `TRYON_MODEL`, the ratio for a 3:4 and a 9:16 photo, 1K, `store: false`.
- Allowance and caps: a try-on takes a `tryon` use and one of today's try-ons, not studio's; studio and try-on each
  taking their last slot at once; given back when Google draws nothing, to the month and day it was taken from even
  across midnight UTC; the daily cap refuses the 41st on staging; no try-on starts when the day's Claude budget
  can't cover the check.
- Attempts: the same UUID used for a studio photo and a try-on on one device stays two attempts (markers, receipts,
  hold); a studio marker made before this deploy still works; a held picture comes with the remaining count; a
  second ask while drawing hears "in progress".
- The check: the request carries the fixed prompt and every image; each code is shown or blocked as above; a
  blocking code or no verdict sends no picture and holds none.
- The record and the totals: no image, name or device key; try-on counted apart from studio.

**App (Swift Testing)**

- `BodyPhotoCheck`: each row of the table from Vision findings (no person, two people, no face, no hips, small,
  landscape, no ankles gives a warning only).
- Consent: nothing is sent unless Claude and try-on are both allowed, checked right before the send; Continue on
  the AI explanation doesn't turn try-on on; a no stays a no.
- Storage: the photo is written with complete protection and excluded from backup; it's not in the closet export;
  Delete my photo removes it and every kept picture; a new photo removes the kept pictures.
- The request: each piece's role from the outfit (an outfit with two tops gives under top and top the right way
  round); a piece's studio photo used over its cutout; a piece with no photo stops it; more than 10 pieces stops it;
  the photo re-encoded with no metadata and within the size limit.
- A reply for a deleted or replaced photo isn't kept; asking again happens only while the screen is open.
- Each failure row shows its wording.

**The background, and quality, on staging**

- A runner (`scripts/tryon-run.sh`, like the ingestion runner) sends a set of photos and outfits through staging
  and reports, for each, the check's codes and a background score: how much the area outside the person changed,
  using Vision's person mask on the photo and the picture. Its inputs live outside the repo and are passed by path;
  nothing it reads or writes is committed.
- Run on Nadav's test photos (with his yes, as before) before FitMe β gets the button, and again after any prompt
  change. Target: the bridge photo's background kept, faces kept on all, no piece missing.

**By hand**

- The session checks every screen in the Simulator, with Nadav's test photo loaded from outside the repo (with his
  yes) and a few deliberately wrong ones (two people, no face, too small).
- Nadav tries it on his phone in FitMe β with his own photo and closet.

## Order of work

1. Proxy: route, prompt, check, allowance, caps, record, tests. The session deploys it to staging and runs the
   runner (costs about $3 for about 30 try-ons, with Nadav's yes).
2. App: the permission, your photo (storage, the photo screen, the checks), Settings.
3. App: See it on me, the waiting, the picture, failures, the kept picture.
4. Privacy: privacy.html, APP_PRIVACY.md, PrivacyInfo.xcprivacy, the Children line. Published with the build that
   has try-on.
5. FitMe β build for Nadav's phone. Production proxy and the App Store only with his yes.

## Needs Nadav's yes

- The permission's wording, and that it's asked on its own (not by the AI explanation's Continue).
- 30 try-ons a month per phone; 40 a day on staging and 100 a day on production across FitMe.
- The permission as an exception to "one explanation turns everything on".
- Keeping the last picture per outfit on the phone.
- FitMe's age rating checked as 18+ in App Store Connect, and the Children line.
- About $3 for the staging runner on his photos.
- Each production proxy deploy, and when try-on leaves FitMe β.

## Not in this version

- A live camera with a body outline and checks on the preview.
- Several photos of you, poses, or angles; the back of an outfit.
- Saving to Photos or sharing.
- Try-on for a single piece from the closet, or for a shop's piece in "Check before you buy".
- 2K pictures ($0.05 instead of $0.034 to draw); left until the 1K picture looks too soft on the phone.
- Moving studio photos to Nano Banana 3.

## Codex on this plan (2026-12-16)

Codex (`gpt-6.2-sol`, read-only) read the plan against the code. Each point was checked; all were taken:

- Attempts, receipts and the hold must be looked up by kind, not only digested by it, or a try-on receipt could
  settle a studio photo with the same UUID (`attempt.ts`, `device.ts`, `worker.ts`).
- The second daily cap needs its own counter, not a second limit on studio's `images`; a use given back must go to
  the month and day it came from (a gap studio photos already have).
- The check runs on Claude's shared daily budget: checked before Google is asked, with an estimate that grows with
  the images.
- The routes need a server-side switch, off on production: a hidden button doesn't stop a direct call.
- The screen lists the outer of two tops first, so layering comes from explicit roles; outfits can hold more than 8
  pieces; names are user-editable text and are dropped.
- 3:4 doesn't fit every portrait photo: the ratio follows the photo.
- The verdict is codes only, enforced by the proxy, and a rejected picture isn't sent (studio's are).
- Consent: shown again from Settings' switch, checked again on a re-sign, a recorded exception to the 2026-12-10
  decision; no sends in the background.
- Privacy wording: chat photos already may show the user; Google's monitoring copy and its narrow training use,
  Anthropic's retention, the held picture, and what deleting can't reach all need saying; whose photo it is can't be
  checked.
- Not verified: CPU, memory and latency with a 4 MB request and 12 images in one check, to be measured on staging.
