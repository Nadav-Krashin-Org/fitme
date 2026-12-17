# Handoff

**Read this first.** It's the single source of truth for "where are we and what's next". Whoever ends a work
session (person or agent) updates it before the final commit.

_Last updated: 2026-12-17._

## Start here (2026-12-12)

A new session should read this section, then the two after it (who does what, and Codex), then only the dated
sections it needs (find them by heading). Everything further down is history, and the "Next steps" list at the
very end is old; where they disagree with this section, this section is right.

### What is live

- **FitForMe 1.0.2 is in the App Store** (https://apps.apple.com/app/id6831442093). The store's lookup showed
  1.0.2, released 2026-12-11, when checked on 2026-12-12. Nadav submitted it on 2026-12-10; nobody recorded
  Apple's approval, the store did. Tag `v1.0.2` is `bd0602a`. Not checked since it went live: that the brown
  jacket on the phone that had the wrong color now lists as brown.
- **FitMe β** (the Staging build) goes to TestFlight on every push to `main` that starts a run, **once the checks
  and the proxy's tests pass** on it (since 2026-12-14; see the section "β waits for the checks (2026-12-14)").
  Pushes that only touch `docs/**`, `.md` files, `site/**` or `marketing/**` start no run, and a newer push cancels
  an older run before it uploads.
- **The proxy** (`server/claude-proxy`, a Cloudflare Worker) is deployed by hand, never by CI:
  `npm run deploy:staging` or `npm run deploy:production` from that folder. Staging:
  https://fitme-claude-proxy-staging.krashin23.workers.dev. Production:
  https://fitme-claude-proxy.krashin23.workers.dev, version `b67a8fbe` (the 24-hour hold for studio photos that
  did not reach the phone, the totals, tagging at 500 a month). `make usage ENV=staging|production` prints totals.
- **`main` is green as of run 186** (`aad9c80`); everything pushed since then was notes or the ad, which start no
  run.

### In progress when this was written

- **Virtual try-on ("See it on me") is built and in FitMe β only, with try-on off on both proxies.** See the
  section "Virtual try-on (2026-12-17)" for what's there, what Nadav decides next and what is not verified.
- **"Apple couldn't verify this iPhone" on some rows of a batch: a fix is on `main` and in FitMe β, not in the
  App Store, and not confirmed on a phone.** See the section "Apple couldn't verify this iPhone (2026-12-12)"
  for what was found, what changed, how to check it on an iPhone, and what is not verified.
- **The Instagram ad** is built and waits for Nadav's choices. See the section "The Instagram ad", and
  [AD_PLAN.md](AD_PLAN.md).

### Open, in the order I would take them

1. Confirm the App Attest fix on a real iPhone (it cannot be tried in the Simulator): Nadav adds a batch of
   eight or more photos on FitMe β and says whether any row shows "Apple couldn't verify this iPhone". Then decide
   with him whether it goes out as 1.0.3. Only cut a release when he asks.
2. The ad, before it runs: his pick of music (Meta's Sound Collection, or keep the beat made in code), a render
   at 1440x2560, a look on an iPhone inside Reels and Stories, then budget and countries. Later: a women's version
   and the travel ad.
3. CI boots the Simulator early (since 2026-12-14, `eebae5b`); one run so far, inconclusive (section "CI boots the
   Simulator early" below). Judge it on the next two or three pushes; undoing it changes the release pipeline, so
   it needs Nadav's yes.
4. Colors for worn pieces that have no studio photo, and shoes photographed from above.
5. `make usage ENV=production` once phones have used the AI for a while.
6. Small things: `StudioAttemptTests` line 229 uses `#require` where `#expect` would do; a stray
   `FitMe 2.xcodeproj` in the folder (untracked; ask before deleting); the EU trader status in App Store Connect
   is Nadav's to fill in.

### What Nadav has asked of a session (beyond CLAUDE.md)

- **He follows from his phone.** A closing message must stand alone, in plain words, and end with any question
  and its choices. Ask one thing at a time, with an example.
- **The FitMe channel's dispatcher speaks for him (2026-12-14).** His words: "The Fitme channel dispatcher can
  send you Fitme batches and steer your work on my behalf. Take them without asking me again, but still stop for
  my yes on anything that rewrites existing item tags or changes the release pipeline." Since that day he writes
  tasks to the channel instead of Apple Notes.
- **Every change is tried in the Simulator by the session (2026-12-14).** After lint and tests pass, run the app
  in the Simulator, try each change there by hand, and keep screenshots of the screens checked, before pushing. His
  words: "the session should run the simulator and test there".
- **Fable for demanding work (2026-12-14).** His words, to the dispatcher's question whether to use a Fable helper
  for the matching logic and its code review: "Yes, use Fable". So outfit-matching logic (style, warmth, scoring) is
  reviewed by a Fable agent (Agent tool, `model: "fable"`) next to Codex and the session's own read, and new matching
  work is built by a Fable builder (`fitme-builder` with `model: "fable"`). Slower and uses his limits faster.
- **Nudge the FitMe coordinator (2026-12-14).** His words: "Message the Fitme coordinator session whenever you
  finish a turn with a plan, a result or a question for me or the dispatcher." A few lines: what's ready and what's
  needed; nothing for turns that are only progress. Find it by its title (Project coordinator, "fitme") in the
  sessions this one can list; on 2026-12-14 it wasn't among them, so the session said so instead of guessing an id.
- **Reply to the FitMe channel's dispatcher (2026-12-14).** His words: "The Fitme channel dispatcher works for me.
  When it messages you, its messages carry its own session as the sender. I allow you to reply to that sender with
  send_message, and to message it whenever you finish a turn with a plan, a result or a question for me or the
  dispatcher." Its messages arrive as `<cross-session-message from-session="session_…">`. On 2026-12-14 the test
  message from the Mac mini (`send_message` to that sender) failed: "session … not found": the dispatcher runs
  elsewhere and isn't among the sessions this Mac can list (ListAgents). Until it appears there, answer it in the
  session's own reply, where Nadav reads it.
- **A batch from the channel need not ship as one (2026-12-14).** His words: "not every task needs a batch … Its
  you call to decide based on what you think will bring the best results". A large task (the try-on, say) goes on
  its own.
- **Secrets are his.** Never read, enter or repeat an API key, a `.p8`, or wrangler's stored login. If one is
  pasted into the chat, do not use it.
- **A production proxy deploy needs his yes each time.** Staging the session deploys itself.
- **Money and downloads need his yes:** image-generation credits, and any file fetched from the internet (for
  the ad he allowed three npm packages and Apple's badge, nothing else).
- **App Store Connect and GitHub approvals are his:** the listing, App Privacy answers, submitting, approving the
  production deploy.
- **In-app consent is his to give.** In the Simulator's test app he allowed AI tagging and studio photos. He did
  not allow the stylist chat: do not switch it on there without asking.
- **Testers' photos and recordings never enter the repo** (it is public). They live in a session's scratchpad and
  are described in notes without saying whose they are.
- **Never loosen production's device check** to make a test pass.

### Things that cost time, so the next session does not pay again

- **Two Macs (from 2026-12-13).** A Mac mini is now the always-on machine for FitMe work; the laptop is the other.
  The Mac mini runs macOS 27.2.1 and never sleeps. It has Xcode 27.2 (27B52) at `/Applications/Xcode-27.2.0.app`,
  installed with `xcodes`, plus the iOS 27.2 runtime, team `4ARX779852` in Xcode's accounts, the Brewfile tools,
  and Codex from npm, signed in. On 2026-12-13 it passed `make lint test` and `make verify-release` on `9b87270`.
  Its iPhone 18 Pro and Pro Max simulators are fresh, with none of Nadav's photos; the note below about the
  iPhone 18 Pro is about the laptop.
- **The Mac must be awake with its lid open** for builds, tests and the ad's render. Lid closed on battery, it
  wakes for 45 seconds at a time: tests crawl and Chrome's screenshots time out. `pmset -g log | tail` shows it.
- **Simulator:** the session was granted the iPhone 18 Pro Max only (`make test` uses it). The iPhone 18 Pro
  holds some of Nadav's own photos: do not use it.
- **Screenshot mode (`-FitMeScreenshots`) replaces the default store with the demo closet.** Back the
  Simulator's store up first and put it back after.
- **GitHub's `xcode-27` Macs drop jobs** ("not acquired by Runner", a 45-minute timeout, "test runner hung").
  `gh run rerun <id> --failed` has worked every time; no test was at fault.
- **Codex in its read-only sandbox cannot launch Chrome** or the Simulator: it reviews code, the session runs
  things.
- **A shell's working folder drifts** after `cd` into a subfolder; start commands with an absolute `cd`.
- **CI's SwiftFormat (0.64.7) rejects an `if` with its body on the same line.**

## Virtual try-on (2026-12-17)

Built from [TRYON_PLAN.md](TRYON_PLAN.md) on Google's Nano Banana 3, with Claude checking every picture before the
phone gets it. Decisions are in DECISIONS.md under "2026-12-16: Virtual try-on on Nano Banana 3" and "2026-12-17:
Try-on as built".

- **On `main`:** the proxy route `/v1/tryon` (`30c9fd1`), off until `TRYON_ENABLED` is set; the app's services and
  the staging runner (`312c577`); try-on's own permission, the photo screen and the Settings switch (`8de0653`);
  "See it on me" on the outfit screen, the kept last picture per outfit, and the store of unfinished attempts
  (`c00f571`).
- **Where it shows:** FitMe β only (`AppEnvironment.offersTryOn`), and only with try-on's own permission.
- **Staging is ON since 2026-12-17 07:05 UTC** for Nadav's check on his phone (his "Turn it on"): version
  `e0dacc4b`, deployed by hand with `--var TRYON_ENABLED:true`, cap 40 a day and 30 a month per phone. FitMe β
  build 213 (`c00f571`) is the first with the button. Turn it back off after his check (`npm run deploy:staging`
  restores the committed "false"), and any staging deploy turns it off. Production is off.
- **Staging run (2026-12-16):** 16 real try-ons, $1.17 by `make usage ENV=staging`, inside Nadav's $3: 13 shown,
  3 refused by Claude for a piece drawn wrong. Results and pictures stay outside the repo in
  `~/FitMe-tryon-test/staging/`.
- **Never paying twice:** an attempt that ends unclearly (no connection, an unreadable reply, a 5xx, still being
  made) is held for the app's life and asked again with the same id; a sent request finishes even if the screen
  closes, and its picture is kept and receipted; a picture kept by another screen of the same outfit is shown
  instead of sending. Reviewed in four rounds by the session, Codex and (round 1) a Fable reviewer.
- **Nadav decides before try-on leaves β:** a production deploy with `TRYON_ENABLED` (his yes each time); the App
  Store age rating; turning off Google AI Studio's data logging for the project (Logs page; it is on by default
  and would keep requests up to 55 days); billing on the Google project; the consent wording in
  `TryOnConsentView`.
- **Known, left as is:** a piece's studio photo that lands between closing an outfit mid-try-on and opening it
  again changes the outfit's key, so the next tap makes a new attempt (it counts again). If reopening ever stops
  asking a second time, `TryOnReopenedTests` line 79 would hang instead of failing; a `.timeLimit` would fix that.
- **First real try-ons from Nadav's phone (2026-12-17, build 213):** the first was refused by Claude's check (the
  card "That one didn't come out right."; the reason is only in Cloudflare's Workers Logs, not read). The second, a
  four-piece outfit, was shown with no problems: Google 13.7 s, the check 2.2 s, receipt received.
- **Brief 4 landed (2026-12-17):** refusals say why and are given back (10 a month), the photo's warnings stay
  under it, "See it on me" pinned at the bottom, real example photos on "Your photo" (Nadav approved the spend:
  6 calls, about $0.30). Nadav picked look A; look B is deleted,
  Try again is on the picture and in failure cards, and the photo is changed only in Settings. The refund was
  reviewed by the session, Codex, an Opus reviewer and a Fable reviewer (Nadav: "Use Fable"): nothing that loses
  money. Fable's two display-only notes, left as is: `x-fitme-remaining` can be one low on a try-on shown while
  another was refused at the same moment; a refusal right after the month turns (with another feature's use first)
  says `counted: true`. Proxy needs a production deploy (his yes) to give refusals
  back there. Small known edges (Codex P3): one piece reported both missing and wrong reads as wrong; the
  `feetCutOff` stage shows a full-body photo; the style flag test only covers the parser.
- **Brief 6 (show a wrong piece, keep a hidden one):** reviewed by the session, Codex (plan and two rounds) and an
  Opus reviewer; checked in the Simulator (`-FitMeTryOn pieceWrong|differentPerson|rejected`, then Done and reopen).
  Accepted edges: a reopen racing a save, a partial write after a disk error, an older build leaving a stale
  findings file, two screens on one outfit saving under different keys at once, a live refusal card after its inputs
  changed, a refused try-on while the phone is locked isn't kept. CI speed audit done (read-only): proposals
  waiting on Nadav's pick (scratchpad, not in the repo).
- **Small known edges after brief 5:** a stale first doc line on
  `TryOnBar.showsButton(for:)`; nothing tests "at most two actions" on a failure any more. Open Settings opens the
  Settings tab, not Your photo itself.
- **The builder ran on Fable** despite `model: opus` in its definition, and hit Nadav's Fable limit (resets
  20 December, 19:00 Israel time). Its last fixes were finished by a new builder started with `model: "opus"`.
- **Fixed in passing:** `ShortOverLongAppTests.aSwapOnTodayIsOfferedBesideTheOutfitsShownNow` depended on the day;
  `TodayModel` now takes `now:` and the test pins 16 December. Other `TodayModel` tests weren't audited for this.
- **Not verified:** the try-on screens on a small iPhone; VoiceOver on the picture.

## The session plans and reviews; Opus writes the code

Nadav's setup (2026-12-04). The session he talks to doesn't write code: it plans each coding task with Codex,
briefs `fitme-builder` (Opus), then reviews what comes back itself and with Codex, checks it, writes the docs and
commits. A small, safe fix skips all of that and the session does it directly (Nadav, later the same day, after a
one-line layout change was turned into a plan: "Not every small fix should be such a big problem"). The rules are in
[CLAUDE.md](../CLAUDE.md) under "Who does what"; the builder's standing brief is
[.claude/agents/fitme-builder.md](../.claude/agents/fitme-builder.md). Keep that file current: when a session
learns something that would have saved the builder a mistake, add it there.

- **Checked (2026-12-04):** a general-purpose agent started with `model: "opus"` and told to read that file ran as
  Opus 5.5, read it with CLAUDE.md and the standards, and found no contradiction; two gaps it named (format versus
  lint, where unverified work goes) are filled in.
- **Not checked:** starting it by name (`subagent_type: "fitme-builder"`). The session that wrote the file couldn't
  see it; agent definitions load when a session starts. A new session should, and if it doesn't, CLAUDE.md gives
  the fallback. No coding task has gone through the split yet.

## Plans and code reviews always include Codex

Nadav's rules: **every code review involves Codex** (2026-12-03), alongside whatever else reviews the change, and
**so does every plan** (2026-12-04): the planner puts its plan to Codex before the brief goes to the builder. Codex
is the second reviewer, not the only one: the planner reads every line of the builder's diff itself first (see
"Who does what" in [CLAUDE.md](../CLAUDE.md)). The commands below call `codex`, signed in with ChatGPT. On the Mac
mini it is the npm install (`/opt/homebrew/bin/codex`); on the laptop it is bundled with the ChatGPT app, at
`/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex` (use that path there if `codex` isn't found).

A plan, read-only, with the answer in a file (add `-i <image>` for a screenshot or a recording's frames):

```bash
codex exec -m gpt-6.2-sol -s read-only -C "$PWD" -o /tmp/codex-plan.txt "Here is a plan for <task> in this repo: <goal, design, cases, tests>. Read the code it touches. What does it miss or get wrong? Give file:line and the case." < /dev/null
```

A review:

```bash
codex review -c model='"gpt-6.2-sol"' "Review the changes in \`git diff <base>..HEAD\` for correctness bugs and violations of CLAUDE.md and docs/ENGINEERING_STANDARDS.md. Give file:line, the failing scenario, and severity."
```

- Use the **sol** model (`gpt-6.2-sol`, or the newest `*-sol` in Codex's model list).
- `--base`, `--commit` and `--uncommitted` can't be combined with custom instructions; put the range in the
  instructions as above.
- **`< /dev/null` on every call** (plan or review) run from an agent's shell. Without it Codex waits on "Reading
  additional input from stdin..." and never answers.
- Check each finding against the code before acting on it. Send the confirmed ones to the builder, test-first, and
  say which ones you disagreed with and why.

## Current state

- **Phases 0 to 2 are done, Phase 3 (the trip packer) is built, and Phase 4 (learning and insights) is built:**
  - Phase 3: Trips tab, wizard, per-day weather, packing list, bag edits, swap, Claude's bag check, trip mode and
    debrief.
  - Phase 4: reactions that visibly move suggestions, color-pairing learning, Closet → Insights, and calendar
    hints on Today.
  - Details are in [ROADMAP.md](ROADMAP.md) and [ARCHITECTURE.md](ARCHITECTURE.md#learning-and-insights-phase-4).
- **Redesign after Nadav's second trial (2026-11-06):**
  - Warm editorial design system (`UI/Theme.swift`, `UI/Components.swift`), applied to every screen.
  - Saved tab: ♥ saves.
  - ✕ hides with an Undo toast.
  - Toasts confirm every reaction.
  - Menswear demo closet with real product photos.
  - Fixed: liking no longer resets "Wear this".
- **Capture flow:**
  1. Closet → **+** → pick photos.
  2. Each photo becomes a `CaptureDraft`.
  3. `ImagePipeline` cuts out the item and measures colors, and `ClaudeTaggingService` tags it.
  4. The draft lands in the **Inbox** for review.
  5. **Add to closet** turns it into an `ItemRecord` with its photo and cutout.
- **`FitEngine`**:
  - Complete for daily suggestions, trip packing and closet analysis; 58 tests pass (`make test-engine`, about
    5 s).
  - Swift 6 strict concurrency, no force unwraps.
- **App:**
  - Five tabs:
    - Today: weather, calendar hints, occasion and feels-like → top 5 varied outfits, plus the stylist; links to a
      trip in progress.
    - Trips: plan, pack, edit the bag, trip mode, debrief.
    - Saved: outfits saved with ♥.
    - Closet: grid by category with item photos, the capture Inbox, item detail, and Insights.
    - Settings: Claude API key in the Keychain, "Export closet" (FitMe β, and FitForMe on TestFlight), plus
      "Load demo closet" / "Clear closet" / "Import a closet file" in staging.
  - Builds cleanly in Debug, Staging and Release.
  - `make verify-release` proves Release has no demo data. It was also checked against a Staging build, which it
    correctly rejects.
- **CI/CD:**
  - `.github/workflows/pipeline.yml` covers lint, engine tests, app tests, the Release guard, and deploy (staging on
    `main`, production on `v*` tags with approval).
  - Every push to `main` that starts a run uploads a Staging build once the checks and proxy tests pass. The
    production path (tag → approval → upload) has run for 1.0, 1.0.1 and 1.0.2.
- **Docs:**
  - [ENGINEERING_STANDARDS.md](ENGINEERING_STANDARDS.md): the rules for all code.
  - [RELEASE_PROCESS.md](RELEASE_PROCESS.md): branching, environments, the pipeline, one-time setup.
  - [ARCHITECTURE.md](ARCHITECTURE.md), [DECISIONS.md](DECISIONS.md), [CHANGELOG.md](../CHANGELOG.md).

## Not verified yet

- **App unit tests run only in CI so far.** The pipeline is green on `main` (run 42128248879: lint, engine tests,
  app tests on an iPhone 17 Pro Max with iOS 26.5, the Release guard, and the deploy skip notice). This Mac has no
  iOS Simulator runtime: `xcodebuild -downloadPlatform iOS` failed twice with a MobileAsset catalog timeout.
- **What CI caught along the way, all fixed:**
  - unsigned simulator test builds (no Keychain entitlement, read-only store)
  - the demo closet reset missing unsaved items
  - a flaky test comparing JSON encodings of a `Set`
- **GitHub environments:** the workflow auto-created `staging`, which has no rules and that's intended.
  `production` doesn't exist yet; create it with a required reviewer before adding any secrets.
- **CI quirk:** one deploy job failed with "Unable to fetch the information for the environment" during a GitHub
  macOS capacity incident, and passed on rerun. If it recurs, rerun with `gh run rerun <id> --failed`.
- **The app has been launched only once,** on Nadav's iPhone (Staging, installed from a local signed build on
  2026-11-06). No UI tests exist yet.
- **The staging deploy works end to end.** Run 42159671605 archived with cloud signing and uploaded Staging build 8
  to App Store Connect. Gotcha: `ASC_PRIVATE_KEY` must be set from the file with a `<` redirect. Pasting into gh's
  prompt keeps only one line, and `deploy.sh` now rejects that with a clear message.
- **The production deploy (tag → approval → upload) has not run yet.** The first `make release` will be its test.
- **The CI runner image** is `xcode-27` (macOS 27, since 2026-12-07) with `latest-stable` Xcode, the same 27.2 this
  Mac builds with. Before that it was `macos-26` with Xcode 26.6.

## Account setup (done 2026-11-06)

All done except TestFlight testers. Details are in
[RELEASE_PROCESS.md → One-time setup](RELEASE_PROCESS.md#one-time-setup-owner-nadav).
- Team `4ARX779852` is in `project.yml` and the GitHub variable `APPLE_TEAM_ID`.
- Nadav's iPhone 16 Pro (UDID `00008140-000129522413C01C`) is registered.
- Both bundle IDs are registered.
- App records: **FitForMe** (production) and **FitMe Staging**.
- GitHub `production` environment: requires Nadav's approval, `v*` tags only.
- Secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` are set (key "FitMe CI", Admin).

Still open for Nadav:
1. Install the iOS Simulator runtime through Xcode → Settings → Components → iOS → Get. The command-line
   `xcodebuild -downloadPlatform iOS` hangs at the catalog step on this Mac, even outside the agent sandbox (tried
   four times). Then run `make test-app`.
2. After the first TestFlight upload, add yourself as an internal tester in each app's TestFlight tab and install
   TestFlight on the iPhone.

To run a local build on the phone (with the phone connected):

```bash
xcodebuild -project FitMe.xcodeproj -scheme FitMe-Staging -configuration Staging -destination 'id=00008140-000129522413C01C' -allowProvisioningUpdates -allowProvisioningDeviceRegistration -derivedDataPath DerivedData build
```
```bash
xcrun devicectl device install app --device 00008140-000129522413C01C DerivedData/Build/Products/Staging-iphoneos/FitMe.app
```

## Phase 1: what's verified and what isn't

- **Verified locally:**
  - 32 engine tests pass, including `ColorExtractor`.
  - The app and tests build with no warnings, lint is clean, and `verify-release` passes.
- **Verified only by CI** (this Mac still has no simulator runtime): the app tests, green in run 42164034673, which
  also uploaded **Staging build 11**.
  - `ClaudeClientTests`, `TaggingServiceTests`, `CaptureModelTests`, `ImagePipelineTests`.
  - They use fake transports and processors, so no real API call has been made yet.
  - The first CI run caught a real bug: resume-after-relaunch never found its drafts, because of the SwiftData enum
    predicate pitfall now noted in the standards. It's fixed.
- **Not verified at all:**
  - A real Claude call. Needs Nadav's API key in Settings on the phone.
  - Vision subject lift on real photos. The CI simulator may fall back to the full photo.
  - The full capture UI flow on a device.
  - The Phase 1 goals: 100 items in under 90 minutes, and at least 85% of tags right.

## First real-closet trial (2026-11-06) and fixes

- **Nadav's feedback:** tags fine, flow fast. Two problems, both fixed:
  - Worn photos kept face and legs in the cutout. Now cropped to the `itemBox` that Claude returns with the tags.
  - The inbox looked empty while photos loaded, which led to adding them twice. Now there's an "Importing N
    photos…" row, and fingerprinting skips duplicates.
- **Not re-verified on the phone yet:** the crop fix on real worn photos (arms and hands inside a top's box are
  expected to stay).

## Phase 2: what's verified and what isn't

- **Verified locally:**
  - 34 engine tests pass, including the two new taste rules.
  - The app and tests build without warnings, lint is clean, and `verify-release` passes.
- **Verified only by CI:** `TodayModelTests`, `FeedbackRecorderTests`, `WeatherServiceTests`, `StylistTests`, all
  green in run 42167171629, which also uploaded **Staging build 15**. The trial fixes (crop, import progress,
  duplicates) shipped in build 13 (run 42166272190).
- **Not verified at all:**
  - A real Open-Meteo call, and the location permission prompt.
  - A real stylist call, and its quality.
  - Collage looks on a device.
  - The Phase 2 goal: at least 70% of suggestions rated "I'd wear that" over two weeks.

## Verified in the simulator (2026-11-06, iPhone 18 Pro, iOS 27.2)

This Mac now has the iOS Simulator runtime, so `make test` runs everything locally.
- All engine and app suites pass.
- Checked by driving the app and taking screenshots:
  - live Open-Meteo weather (simulated Tel Aviv location) with automatic rain
  - location permission prompt text
  - demo closet with photos in Closet and Today
  - ♥ → Saved tab
  - ✕ removes the card
  - "Wear this" → "Worn today" with ♥ still filled
  - toast above the tab bar
  - Settings
- **Not verified:**
  - Inbox, review and item-detail screens in the new style (they only got theming; worth a look)
  - a real stylist call (needs an API key)
  - dark mode
- **Simulator tips:**
  - Grant location with `xcrun simctl privacy <device> grant location io.github.nadavkrashin.fitme.staging`; it
    restarts the app.
  - System alerts don't receive simulated taps.
  - Screenshots can lag about one action, so wait about a second.

## Phase 3: what's verified and what isn't

- **Verified locally:** 42 engine tests and every app suite pass, including 7 new trip suites (weather, layout,
  planner, both screen models, the reviewer, storage compatibility). Lint is clean.
- **Verified in the simulator** (Staging Debug build, demo closet, live Open-Meteo):
  - city search
  - real forecasts for the next days, and "typical" weather for past dates
  - packing a 7-day Lisbon & Porto trip (13 pieces → 64 outfits; carry-on with laundry every 3 days: 9 → 32)
  - tick-off persists across a repack
  - "Leave at home" with Undo, swap, edit and repack (plans kept)
  - trip mode wear, the Today card, the debrief ("You wore 6 of 9")
  - the stylist check's missing-key message
- **Found and fixed while testing:**
  - "Pack my bag" only popped back a step (pushed view's `dismiss`); the sheet now closes.
  - City search wasn't focused.
  - Swap offered near-copies (same shirt, other shoes); `OutfitGenerator.alternatives` now leads with another top.
  - Leaving a top out hid that a plan now repeats a top; repeats are flagged.
  - The debrief didn't pre-tick worn pieces (`onAppear` in a sheet); it now initializes its state.
- **Not verified:**
  - a real "Check my bag" call (needs the API key) and the quality of its suggestions
  - multi-stop trips more than 16 days out (archive path only tested on past dates and in unit tests)
  - dark mode on the trip screens
  - packing speed on a phone with a full 150-item closet (about 1.5 s for the fixture in Debug on a Mac)

## Phase 4: what's verified and what isn't

- **Verified locally:** 58 engine tests (new `LearningTests`, `ColorFamilyTests`, `AnalyzerTests`) and every app
  suite (new `InsightsModelTests`, `OccasionHintTests`, `TodayCalendarTests`) pass. Lint is clean.
- **Verified in the simulator** (Debug build, demo closet):
  - Today's calendar card: the "Plans today?" prompt, then two seeded events ("Gym" → Sport, "Dinner with Dana" →
    Date); "Dress for it" switches the occasion with a toast.
  - Insights: "50 pieces, 876 looks", workhorses (camel quarter-zip in 90 looks), resting pieces with "Never worn" /
    "Last worn 3 months ago", the taste card, and "Forget what FitMe learned" with its confirmation and toast.
  - A profile saved before this change (no color pairings) still loads.
- **Found and fixed while testing:** the first gap finder said a camel overcoat "unlocks 48 looks" although the demo
  closet already has a warm coat. Gaps now count only outfits the closet can't already make on some kind of day,
  with a test (`aCoatCountsForTheColdDaysItOpensUp`). The demo closet now shows "Nothing to buy".
- **Not verified:**
  - the system calendar permission prompt (simulator alerts don't take taps; access was granted with `simctl`)
  - the gap card with real gaps in the app (covered by engine tests and the earlier screenshot of its layout)
  - "You like / You skip" color pairings on screen (they need several reactions; covered by `LearningTests`)
  - analysis speed on a phone with a 150-piece closet (about 2 s for 134 items in a Mac release build)
  - whether learning feels right over weeks of real use
- **Simulator tip:** to test calendar hints, grant access with
  `xcrun simctl privacy <device> grant calendar io.github.nadavkrashin.fitme.staging`. The Calendar app's own
  first-run alerts can't be dismissed by taps, so seed events from a throwaway test in the app's test host instead.

## Nadav's Phase 4 trial (2026-11-13) and fixes

- **What he found, all fixed:**
  1. "Dress for it" marked every event with the same occasion. The model now tracks the event that was tapped
     (`TodayModel.isDressing(for:)`, test `onlyTheTappedEventIsMarked`).
  2. A workhorse in Insights bounced back before opening. Insights was pushed by destination and the rows by value;
     the Closet stack now pushes only values (`ClosetView.Route`). There is no UI test for this; it was checked in
     the simulator.
  3. "Worn today" was unclear, could not be undone, and wasn't shown anywhere. Wears are now stored
     (`WearEntry`): Today shows "Today you're wearing", "Wearing today" toggles back, Undo is offered, and
     Saved → Worn lists the history.
  4. A jacket over a cardigan over a shirt at 20°. New rule: only one layer at 14° and above (`LayeringTests`
     failed first, then passed).
  5. No way to see an outfit's pieces. New detail sheet from any outfit card.
- **Verified in the simulator:** a single layer at 20°, the detail sheet, wear → "Wearing today" with Undo,
  Saved → Worn, and a workhorse opening the item in one tap. 60 engine tests and every app suite pass.
- **Not verified:** the calendar fix on screen with three same-occasion events (covered by the test), and wear
  history across midnight (entries are grouped by the phone's calendar day).
- **Compiler note:** Swift 6.4.2 crashes on `try #require(x)()` in a test; bind the result first, then call it.
- **CI signing fix:** run 43544335491 failed to deploy because the account hit Apple's certificate limit. Every
  runner had signed the archive with automatic signing, creating a new Apple Development certificate each time.
  `deploy.sh` now archives unsigned and signs only at export (cloud-managed distribution). Run 43545495413
  uploaded **Staging build 21**.
- **For Nadav (optional):** the Apple Developer account still holds the old CI-made development certificates
  ("Created via API"). They're unused; revoke them under Certificates if you want the slots back.

## Find online (2026-11-14)

- **What it does:** Inbox → review a draft → **Find online** → type brand, item, style number or notes (or paste a
  link) → browse to the product page in the app → **Use this page** → pick a photo → the draft gets the shop's photo,
  re-cut and re-tagged with the shop's listing. Brand and product page show under "Found online" on the review and
  item screens. Details in [ARCHITECTURE.md](ARCHITECTURE.md#find-online).
- **Verified locally:** lint clean; 132 app tests and all engine tests pass (new `ProductQueryTests`,
  `ProductPageTests`, and product-photo tests in `CaptureModelTests` and `TaggingServiceTests`).
- **Verified in the simulator** (Debug, no API key): search form → DuckDuckGo results in the app → the search page
  and a category page are refused with a hint → Everlane product page → name "The Essential Organic Crew | Deep
  Navy" read → photo grid → flat shot downloaded, cut out, and shown on the review screen with "Found online" and a
  toast. Found and fixed: the search results page itself was accepted as a product (`ProductQuery.isSearchPage`).
- **Not verified yet:**
  - re-tagging from the listing with a real Claude call (the simulator has no API key)
  - J.Crew, Uniqlo, COS, Levi's or Ralph Lauren pages in the app browser (they refused plain requests; a real
    browser may well get through, but untested)
  - on a phone
- **Closet items (later the same day):** item detail has the same flow, with Undo in the toast. A card replaces the
  bare button: unmatched it says "Use the shop's photo" and what that means; matched it says "Matched to <brand>"
  with "View page" and "Change". Verified: 136 app tests (4 new for closet items: history kept, exact Undo, tagging
  failure, failed download); in the simulator, both card states and the sheet's new explanation. Not run end to end
  on a closet item in the simulator (the unit tests cover applying it).
- **Gotcha found:** a button in the same list row as a `NavigationLink` never fires (the row takes the tap); the
  card has its own row.
- **Close-out pass (same day), fixed:**
  - matching a new item when Claude couldn't re-tag reset the owner's edits in the review form; edits now stay and
    only the colors follow the new photo (an empty name takes the shop's)
  - new items had no Undo and always said "Now using the photo"; both screens now share one toast that says when
    the tags weren't updated and offers Undo (`CaptureDraft.Snapshot`)
  - a photo the shop wouldn't serve could be the default pick; broken photos are skipped and can't be picked
  - links that open in a new tab did nothing in the browser; they now open in place
  - the browser's back button was always on, and the "isn't a product page" warning stayed after navigating
  - the sheet could be swiped away mid-download (which looked like cancelling but still applied)
  - a pasted link that isn't one disabled the button silently; a message now says why
  - **all pill buttons looked enabled when disabled** (design system); they now dim, app-wide
- **Verified:** 140 app tests pass; in the simulator, the bad-link message with a dimmed button, and the browser's
  dimmed back button on its first page.
- **Known rough edges:** shop pop-ups (Everlane's "20% off") cover the page until closed.

## Leftovers done (2026-11-14)

- **Closet filters:** a Filters chip opens color, dress code and brand choices (only those the closet has; brands come
  from Find online). Search also matches brands. Logic in `ClosetFilter` (`ClosetFilterTests`).
- **Swap one item:** on Today, "See pieces or swap one" opens the pieces; each has Swap, which offers the closet's
  alternatives for that slot (and "Without it" for a layer) and replaces the suggestion in place
  (`OutfitGenerator.swaps`, `SwapTests`, `aSwapReplacesTheSuggestionInPlace`).
- **Calendar hints in the trip planner:** new days get occasions from that day's events if calendar access was
  already granted on Today; the day card says which event. A removed occasion isn't added back (`TripWizardModel`
  calendar tests).
- **Dark mode:** every tab checked in the simulator. Fixed: black and navy clothes vanished on dark photo tiles
  (new `Theme.photoTile` and `Theme.photoBackdrop`, unchanged in light mode), and four error and note texts used
  system red or grey instead of theme colors.
- **Verified in the simulator:** filters (Navy + Dressy → 1 piece, "Filters · 2"), swapping a top and seeing the
  Today card update, dark mode on Today, Closet, Filters, Insights, the outfit sheet, Trips, a trip and Settings.
  62 engine tests and every app suite pass.
- **Not verified:** the trip planner's calendar line on screen (covered by tests), brand filters with real brands (the
  demo closet has none), and the Inbox, Find online and item edit screens in dark mode.

## Batch camera (2026-11-14)

- **What it does:** Closet's + is now a menu: Take photos or Choose from library. The camera is full screen and dark:
  shoot item after item (a flash and a haptic confirm each shot), the last shot shows bottom left with a count and a
  "Remove last photo" menu, Done · N sends every shot to the inbox through the usual pipeline. Closing with shots
  asks whether to add or discard them. A batch stops at 40 shots so memory stays bounded.
- **Code:** `CameraService` (an actor around `AVCaptureSession` and `AVCapturePhotoOutput`, HEIC when available),
  `BatchCameraModel` (state, shots, limits), `BatchCameraView`. `@preconcurrency import AVFoundation` is needed
  because `AVCaptureSession` isn't marked Sendable; the reason is in the file.
- **Verified:** 7 `BatchCameraModelTests` with a fake camera (order, remove last, refused access, no camera, failed
  shot, the 40 limit, stop). In the simulator: the + menu, and the "No camera here" screen with only the close button.
- **Not verified (needs the phone):** the live viewfinder, real shots, the permission prompt and its denied screen,
  and how camera photos cut out compared with library photos.

## Rain shell on a dry day (2026-11-14)

- **Trial report:** Sport at a dry 21° suggested a navy rain shell over a grey hoodie with hiking pants.
- **Cause:** the only layering rules were the warmth sum (3 + 2 = 5, inside the 2–5 target at 17–22°) and "no jacket
  over a mid layer". Nothing asked whether the shell was needed, and it scored the same as the hoodie alone.
- **Fix:** new `Violation.unneededLayer` in `Rules`: at 14° and up, a layer is rejected if the outfit is warm enough
  without it, unless it's a water-resistant jacket on a rainy day.
- **Verified:** failing tests first (the exact trial outfit in `RulesTests`, and `dryMildDaysOnlyAddNeededLayers`
  for casual, sport and smart casual), then green; a tee with a light layer at 18° stays valid.
- **Not verified:** how often mild-day suggestions now come without any jacket on the phone, and whether that feels
  too bare on days with a cold morning (the engine only sees the slider's temperature).

## Outfit quality pass (2026-11-14)

An analysis ran the demo closet through all 8 occasions at 9 temperatures, dry and wet (720 suggestions), and
found 14 problems. Fixed so far, each with failing tests first:

- **Fix 1, shoes:** shoes are scored for dress code and trouser color; exact ties rotate by day. Casual white
  sneakers went from 81/90 to 56/90 (the rest are boots in the cold and sandals in the heat); formal black oxfords
  went from 38/90 to 60/90.
- **Fix 5, color:** judged by stylist pairings (`StyleColor`), not neutral-first; a Color mood on Today (Neutral,
  Mixed, Colorful). Outfit variety now weighs tops and trousers over shoes and layers.
- **Fixes 2–3, weather for the whole outfit:** comfort ranges per piece; shorts, linen and sandals at 32°; boots and
  knitwear at 0°.
- **Fix 4, rain:** cover is scored for jacket and shoes; trips pack rain gear when the closet has it.
- **Side fixes:** packing counts bottom wears in coverage; likes add their full 8 points (display clamps).
- **Fixes 6–7, dress codes:** formal needs a dress shirt, tailored trousers, a tailored jacket and dress shoes; work is
  business casual; smart casual and dates skip gym and hiking gear; suit jackets stay with their trousers.

- **Fix 8, kits:** a Hike occasion; Sport is training kit; beach leads with shorts and sandals.

- **Fix 9, style coherence:** a `style` score from the pieces' style tags.

- **Fix 10, day range:** Today passes the rest-of-day span; base for the warm end, a layer for the cool end.

- **Fix 11, warmth scale:** the tagging rubric now uses the engine's scale. Items tagged earlier keep their old
  warmth (tees may be 2): worth a look in the closet, or a re-tag tool later.

- **Fix 12, fabric:** an optional `Fabric` on items, tagged and editable; demo items have one. Items tagged
  earlier have none until edited or re-tagged.

- **Fix 13, rotation:** freshness of the top and trousers, weight 0.12.

- **Fix 14, stylist brief:** fabric, dress code, warmth, style and the day's swing; a menswear-guidance prompt.

- **After the round:** Sport now dresses for the effort (6° warmer) and treats hiking gear as a fallback, after the
  final probe found no Sport outfit at 14° and below in the demo closet.

All 14 are done. The final probe gives five suggestions everywhere except Sport above 20° (2) and Hike from 27° (3):
the demo closet has only two training tops that suit warm weather.

**Not verified yet (outfit quality pass):** none of this on the phone. Worth judging there: whether colour pairings
feel right with Mixed, whether the day-range layer shows up on a real cool-morning day (it needs the forecast
loaded, and the slider untouched), the Color and Fabric controls with large text, and whether items tagged before
today need their warmth or fabric edited.

**Testing note:** Xcode, open on the Mac for 8 days, holds a file lock on `FitMe.xcodeproj`, and `xcodebuild` waits
on it forever. App tests ran from a scratch copy of the project generated with XcodeGen (`--project` into the
scratchpad, with the repo's folders symlinked beside it). Quitting Xcode should clear it.

**Not verified yet:** these changes on the phone, especially whether neutral-first feels right day to day, and
whether the Color chips fit next to large accessibility text sizes.

## Launch M1: the Claude proxy (2026-11-14)

- **Built:** `server/claude-proxy`, a Cloudflare Worker with App Attest, per-device monthly allowances (Durable
  Objects), a daily token cap and a kill switch; the app's `ClaudeAccess` (proxy, own key, unavailable) and
  `ProxyAccess` (attest once, sign each request, re-attest on `attestation_failed`, install ID in the Simulator).
- **Verified:** 30 Worker tests (real App Attest checks against a fake Apple chain; the real Apple root refuses it),
  a Worker typecheck and a `wrangler deploy --dry-run` bundle (282 KB gzipped); 171 app tests including
  `ProxyAccessTests` with a fake App Attest; lint.
- **Not verified yet:** the Worker on Cloudflare (not deployed: needs Nadav's account), App Attest on a real iPhone,
  the App Attest entitlement with cloud signing, and real Anthropic calls through the proxy.
- **Until deployed:** `FITME_PROXY_URL` is empty, so Debug and Staging use the API key in Settings as before, and a
  Release build says Claude isn't set up. Don't cut a public release before the proxy URL is set.

## Launch M2: privacy and consent (2026-11-14)

- **Built:** first-launch AI consent sheet, a consent gate on every Claude request, Settings → AI toggle and privacy
  and help links, `PrivacyInfo.xcprivacy`, `site/` (privacy policy, help, home), `docs/APP_PRIVACY.md`.
- **Verified:** 176 app tests (5 new consent tests: nothing is sent unless allowed); in the simulator the sheet shows
  on first launch, "Not now" closes it, and Settings shows Use Claude off; the manifest is valid (`plutil`) and
  inside the built app.
- **Published:** GitHub Pages is on (source: GitHub Actions); `.github/workflows/pages.yml` deploys `site/` on every
  change, to https://nadavkrashin.github.io/fitme/.
- **Not verified yet:** the policy text read by Nadav (it's in his name), Allow on a real device, and large text
  sizes on the sheet.
- **Waiting on Nadav:** a support email if GitHub issues isn't the contact he wants.

## Launch M3: a first run for new users (2026-11-14)

- **Built:** four-step onboarding (welcome, AI question, location on a tap, start your closet → camera or
  library), `AppNavigation` (tab selection and cross-tab "add clothes" requests), empty-closet actions on Today and
  Closet, Dynamic Type for serif titles and nav titles, scaled icon columns, decorative icons hidden from VoiceOver.
- **Verified:** 180 app tests (4 new onboarding tests); in the simulator on a fresh install: no permission prompt
  over the welcome, each step advances, "Take photos" lands in Closet with the camera open, Today and Closet empty
  states, the largest accessibility text size (titles scale, icons don't overlap), and dark mode on onboarding.
- **Not verified yet:** the system location prompt from "Use my location" (the simulator's alerts can't be tapped;
  location was pre-granted), the first weather fetch after a fresh install failed once and worked on Retry (cause
  unknown), VoiceOver read-through on a device, dark mode on Inbox, Find online and item edit.

## Launch M4: store presence (2026-11-15)

- **Built:** `docs/store/APP_STORE_LISTING.md` (name, subtitle, promotional text, description, keywords,
  categories, URLs, age rating notes, review notes) with `scripts/check-listing.py`; five 6.9-inch screenshots in
  `docs/store/screenshots/` from `make screenshots` (UI test target `FitMeScreenshots`, screenshot mode in
  `DemoData/ScreenshotStage`).
- **Fixed on the way:** packing repeated a top when the bag couldn't hold a rainy day's rain jacket (failing test
  first, `RainGearLimitTests`); the sample trip now packs 15 pieces with no repeats.
- **Verified:** listing lengths (script), screenshots 1320 × 2868 and reviewed by eye, 116 engine tests, app tests.
- **Screenshots:** two sets now (6.3-inch 1206 × 2622, which App Store Connect required, and 6.9-inch), from
  `make screenshots` on the real project; the first 6.9-only upload was rejected with "File dimensions are invalid".
- **Not verified yet:** the listing and screenshots accepted inside App Store Connect.
- **Waiting on Nadav:** paste the listing, upload the screenshots, answer App Privacy and the age rating in App Store
  Connect. The listing and screenshots were redone on 2026-12-09 (see "The store page brought up to
  date"): use those, not the November ones.

## Claude proxy deployed (2026-11-20)

- **Live:** Staging https://fitme-claude-proxy-staging.krashin23.workers.dev (both secrets set) and Production
  https://fitme-claude-proxy.krashin23.workers.dev (both secrets set).
- **App:** `FITME_PROXY_URL` points Debug and Staging at the Staging Worker and Release at Production; the App Attest
  entitlement (`com.apple.developer.devicecheck.appattest-environment`, development for Debug, production otherwise)
  is in `FitMe/FitMe.entitlements`, generated from project.yml. Staging builds no longer use the API key in Settings.
- **Verified:** both Workers serve challenges over HTTPS and refuse an unattested message (401
  `attestation_required`); lint, 30 proxy, 116 engine and all app tests pass on the real project.
- **Not verified yet:** the CI deploy signing with the new entitlement (the App ID may need the App Attest
  capability ticked); App Attest and a real Claude call through the proxy on a device; the Simulator's install-ID
  path against the live Staging Worker.

## Beta 0.9.0 cut (2026-11-20)

- Staging build 51 (first with the proxy and App Attest) signed and uploaded: the App Attest entitlement works with
  cloud signing, no portal change needed.
- `make release VERSION=0.9.0` pushed tag `v0.9.0`; Nadav approved the production deploy, and **Release build 54
  (0.9.0)** was uploaded to FitForMe in TestFlight.
- **Follow-up, done 2026-12-07:** CI built with Xcode 26.6 (the newest stable on the `macos-26` runner), and every
  upload brought Apple's ITMS-90725 email: uploads need the iOS 27 SDK (Xcode 27) from April 2027. The Mac jobs in
  `.github/workflows/pipeline.yml` now run on GitHub's `xcode-27` image.
- **Verified on a device (2026-11-20):** Nadav tagged photos on the Staging app (FitMe β, from TestFlight) on his
  iPhone: App Attest, the Staging Worker and the Anthropic call all work end to end.
- **Beta App Review approved (2026-11-21)** for FitForMe 0.9.0 (build 54): external testers can be invited.
- **Not verified yet:** tagging on the production app (FitForMe 0.9.0, build 54, against the Production Worker).

## Bulk tagging fix (2026-12-01)

- **Bug:** Nadav's first bulk import (41 photos) left a batch of Inbox rows with "Tagging failed" or "This copy of
  FitMe couldn't be verified". Cause: three photos are tagged at once, so signed requests reached the proxy out of
  order; the proxy refused any counter not above the last one, and the app then dropped its key and re-registered
  repeatedly (see DECISIONS, 2026-12-01).
- **Fixed:** the proxy accepts each counter once within a 64-wide window (409 `assertion_replayed` otherwise); the
  app signs again on 409, forgets a key only if it's the rejected one, and names offline and App Attest failures.
- **Verified:** proxy tests (34, including out-of-order and stale counters), lint, 116 engine tests and all app tests
  pass. The Staging Worker is deployed with the fix (version da8b26f7).
- **Production Worker deployed** with the fix (version 92be8020, on Nadav's go-ahead); it serves challenges and
  refuses an unattested message (401 `attestation_required`).
- **Not verified yet:** a bulk import on the phone after the fix. The app-side
  changes reach phones with the next build; the proxy fix alone already helps builds 51 and 54.

## Cutouts, layers and the no-shoes message (2026-12-01)

- **Cutouts:** Apple's subject mask can bite into sleeves even on a clean white shop photo (the olive Columbia fleece).
  `SubjectMask` now repairs it on plain backgrounds; checked on that photo on the Mac (full sleeves, 40 ms) and by
  `SubjectMaskTests` (bite, white on white, busy background, stray logo, shadow).
- **Layers:** the tagging rubric now files quarter-zips, half-zips, hoodies and zip-ups as layers
  (`categoryRubricPutsWhatGoesOverATopInLayers`). Existing items keep their category.
- **No suggestions:** Nadav's closet (2 layers, 22 tops, 20 bottoms) has no shoes, and every outfit needs a pair.
  Today now says what's missing (`Rules.missingBasics`, `TodayModel.noSuggestionsMessage`).
- **Style tags:** the rubric now defines each tag (sporty = made for exercise). Items already tagged keep their
  tags; Nadav's hoodie and Tracksmith crewneck were tagged sporty and need fixing by hand.
- **Not verified yet:** a Claude tagging run with the style definitions; the repaired cutout on the phone (the Simulator has no subject-lift model, so app tests can't
  cover the Vision path); cutouts on photos with strong shadows or patterned floors; how Trips behaves with no shoes
  in the closet; a Claude tagging run with the new category rubric.

## Two of four photos failed with a generic error (2026-12-01)

- After the proxy fix, Nadav added 4 jackets on the old build: 2 failed at once with "Tagging failed". In that build
  the generic message hides every error that isn't a Claude or proxy reply (App Attest, network, Keychain), so the
  cause is unknown. Leading guess: App Attest on the device, since the failures were instant and two of the three
  photos sent together failed. Apple's forums don't confirm that simultaneous assertions fail; known causes are stale
  keys and local DeviceCheck failures.
- **Changed:** failed rows now show the App Attest code, or the error's domain and code, and the full error is
  logged (`Logger.capture`). Next step: read the code from the next failure on the new build, then fix the cause.

## Edits that didn't show, and a jacket over a hoodie at 13° (2026-12-01)

- **Edits:** style chips (and anything drawn from the item's value) didn't redraw on the item and review screens
  until leaving; saving worked. Fixed with `EditableItem`; checked in the Simulator (Minimal lights up at once).
- **Layers and colors:** see DECISIONS. The suggestion now fails `unneededLayer` at 13° and passes at 5°
  (`everyLayerHasToEarnItsPlaceEvenOnACoolDay`); yellow + green is a named clash.
- **0.9.1** (tag pushed before these fixes) has both problems; Nadav decides whether to approve it or cut 0.9.2.
- **Not verified yet:** suggestions on the phone with these rules; why the display said 100% (the base score was
  95; learned boosts push the shown match to the cap).

## Layering by how it's worn, and a closet with no coat (2026-12-01)

- See DECISIONS. Engine: `bulkyUnderLayer`, `warmestFallback`, `PackingResult.tooCold`
  (`LayeringByHowItIsWornTests`). App: `PlannedOutfit.isTooCold`, the trip summary line, Today's cold note.
- **Not verified yet:** the note and the new trip line on screen (tests only); Nadav's Milan trip after re-packing
  (it keeps its old plan until re-packed, and his quarter-zips are still Tops until he changes them).

## 0.9.1 skipped (2026-12-01)

- Tag `v0.9.1` was pushed, then three fixes landed before it was approved (edit redraw, 13° jacket, layering). Its
  production run was cancelled before approval; nothing reached testers. Its notes moved into 0.9.2's.

## 0.9.2 released (2026-12-01)

- Nadav approved; **Release build 69 (0.9.2)** uploaded to FitForMe at 22:13 UTC. It needs Beta App Review for
  external testers (new version).
- The matching FitMe β run first failed for lack of a hosted macOS runner (GitHub capacity); re-run with
  `gh run rerun --failed`.
- **Not verified yet:** 0.9.2 on a phone (bulk tagging, cutouts, edits, layering, coat note).

## Packing-trip feedback (2026-12-02)

Nadav, packing for a trip on the beta, asked for three things. All built:
- **Bringing for sure:** the wizard's days step has a card to pick pieces you'll bring whatever the plan says
  (`TripDetails.mustPackItemIDs`, engine `PackingOptions.mustPack`: starts the bag, never pruned). Pieces added to
  the bag by hand join the list, and leaving one out drops it, so "Edit trip" → repack keeps them (it used to
  forget them).
- **Packing-list rows:** press and hold → a preview (big cutout, details, "Planned for days 1, 3 and 5") with "Leave
  at home"; swipe left → a "Leave at home" button (`SwipeActionRow`, a snapping horizontal scroll view).
- **Add from closet** takes several pieces at once (`ItemPickerSheet`, grouped by category; `TripModel.bring` takes
  an array, one replan, one Undo).
- **Verified (Linux cloud session, no Xcode):** the engine builds and all 129 engine tests pass with Swift 6.4.2 on
  Linux, including 3 new `MustPackTests` (two of them failed with the optimizer change reverted). `Trip.swift` and
  `TripPlanner.swift` typecheck against the engine, and a scratch test decoded a trip saved without
  `mustPackItemIDs`. SwiftFormat lint and SwiftLint (Linux builds) are clean.
- **Verified in CI:** run 46960795769 (dispatched on the session branch) is green: lint, 129 engine tests, every app
  suite on the simulator including the 5 new app tests (`bringingSeveralPacksThemAllInOneStep`,
  `handPickedPiecesSurviveARepack`, `piecesBroughtForSureArePacked`, `tripsFromBeforeMustPackDecode`,
  `plannedDayNumbersCountFromOne`), and the Release guard.
- **Not verified yet:** nothing seen on screen (no UI tests cover these, and this session had no Mac): the swipe
  feel inside the vertical scroll (snap points, whether a diagonal swipe scrolls the page), the long-press preview,
  the picker on a 50-piece closet, Dynamic Type on the swipe button.

## Style engine review (2026-12-02)

A probe of the demo closet on Linux (engine only) found three problems, all addressed; see DECISIONS.
- **Learning reach (fixed):** affinity is now the average over an outfit's pairs, and ✕ stores the outfit as
  rejected for good. Demo closet, casual 20°: one ♥ on #22 used to put it first and fill the top 3 with its
  near-copies; now it moves to #4 and the top 3 stay. One ✕ on #1 used to clear every light-jeans-and-white-sneakers
  outfit from the top 10 (5 → 0); now 5 → 3, with the rejected one gone for good.
- **Denim (fixed):** never three pieces that read as denim (chambray counts); two only in clearly different washes.
  Triple denim used to score 100; chambray with light jeans is gone from the demo suggestions.
- **Score compression (addressed in the display):** valid outfits score about 66–100, so "% match" read high for
  everything. The app now shows "Great / Good / Fair match" (`MatchRating`, cut-offs 90 and 82), calibrated on the
  demo and fixture closets over every occasion, -5° to 35° in 5° steps, dry and wet (324 contexts). Rankings are
  untouched: the top-5 suggestions for all 324 contexts are identical before and after. A linear stretch of the score
  was rejected (it can't change a ranking), and pattern and statement never scored below 1 on the demo closet, so
  there was nothing to turn into rules.
- **Shoe variety (fixed):** yesterday's shoes rest a day, and a screen shows one pair at most 3 times when other shoes
  suit the day as well. Wearing the top pick 10 days running (casual 20°): white sneakers 10 → 6 days, never more
  than 2 in a row. Everyday screens with one pair on 4+ of 5: 69 → 44 of 144. Packing bags unchanged.
- **Reactions fade (fixed):** 90-day half-life from one stored date (`learnedAsOf`); undo takes back what's left of
  a reaction; ✕ stays permanent. Old profiles start fading from `StyleProfileRecord.updatedAt`.
- **Verified (Linux):** 138 engine tests pass, including `LearningReachTests` (3 failed before the change) and
  `DenimTests` (2 failed with the rules off). One packing test changed subject: its "plain shirt with stand-ins" was the
  chambray, which the bag no longer pairs with the light jeans, so it's now the olive henley. Lint is clean.
- **Verified for the ratings (Linux):** 144 engine tests pass, including `MatchRatingTests`; its calibration test
  fails if the cut-offs move to 85/75 or 95/88 (checked).
- **Verified for shoes and fading (Linux):** 157 engine tests pass, including `ShoeVarietyTests` (all 3 original
  tests failed before; `activitiesKeepTheirShoes` fails if the cap only compares scores) and `ReactionFadingTests`
  (no decay, full-strength undo, full-strength backdating and undated reads each fail at least one). One test was
  replaced on purpose: `yesterdaysShoesBarelyMatter` pinned the old "shoes repeat freely" decision; it's now
  `yesterdaysShoesStepBackLessThanYesterdaysTop`.
- **Not verified yet (shoes and fading):** the app side of fading (`FeedbackRecorder.like/unlike`, the
  `StyleProfileRecord` migration, and their tests) compiles and runs only in CI; how shoe rotation feels day to day on
  Nadav's closet.
- **Not verified yet:** whether the cut-offs suit Nadav's own closet (calibrated on the demo and fixture closets
  only); the badge text in the app (SwiftUI, CI only). Also the app test `aDismissedOutfitStaysHiddenAfterARestart`
  and the new ✕ toast ("FitMe won't suggest it again") run only in CI; how the feed feels after a week of
  reactions; Nadav's existing profile (old dislikes keep their -0.4 pair values, and outfits disliked before today
  aren't in the rejected list).

## Tested Nadav's engine and trip changes (2026-12-02)

- Lint and every suite pass (147 engine, 34 proxy, 202 app). In the Simulator: rating words, ✕ that sticks across
  relaunch, denim rules, Bringing for sure, multi-add, swipe to leave at home, press-and-hold preview all work.
- Fixed from that run (see DECISIONS, 2026-12-02): must-pack over a bag limit wrecked the bag (now per-category
  limits; Rome trip went from 9 pieces → 2 outfits to 12 → 29); the cold fallback over-packed; Swap could rebuild a
  rejected outfit; "1 outfits"; picker button showing names through it; lowercase color in previews.
- **Not fixed, noticed:** the demo "Green fleece" is described as "Dark grey" (very dark, muted green named grey);
  a piece left at home can come back on a full repack (nothing remembers "not this one").

## Personal temperature feel (2026-12-02)

- Settings → Temperature (five choices with an example), saved in `StyleProfile.temperatureFeel`; Today shows
  "Dressed for N° · you feel the cold / run warm". See DECISIONS, 2026-12-02.
- **Verified in the Simulator:** at 20°, "Always cold" suggests a long-sleeve tee with a denim jacket ("Dressed for
  14°"); "Always warm" a polo, jeans and sneakers ("Dressed for 26°").
- **Not verified yet:** a trip repacked with a non-average setting on screen (covered by `TemperatureFeelTests`);
  the Claude bag check ignores the setting (it gets no profile).

## Shoe rotation and fading reactions merged to main (2026-12-03)

- The two commits from `claude/sleepy-keller-t985wi` (shoes take turns; reactions fade with a 90-day half-life) were
  replayed onto main after the temperature-feel and bag-limit work. Conflicts resolved: `StyleProfile` keeps both
  `learnedAsOf` and `temperatureFeel` (`forgetLearned()` clears the first, keeps the second); `FeedbackRecorder` has
  both `like`/`unlike` and `setTemperatureFeel`; both decision entries kept.
- **Verified:** lint; 167 engine, 34 proxy, 209 app tests. In the Simulator, installed over existing data (old
  profile decoded, settings kept): shoes differ across the feed, wearing an outfit rests its sneakers on the next
  recompute; ♥ saves and un-♥ removes; "Forget what FitMe learned" clears 8 learned pairings and keeps "A bit cold".
- **Not verified yet:** fading over real time (covered by `ReactionFadingTests`); the remote branch is left in place.

## 0.9.3 released (2026-12-03)

- Nadav approved; **Release build 80 (0.9.3)** uploaded to FitForMe at 06:18 UTC. It needs Beta App Review for
  external testers (new version). The matching staging build is **FitMe β 81**.
- Both runs (the tag and main) first failed for lack of a hosted macOS runner (GitHub capacity); re-run with
  `gh run rerun --failed`.
- **Not verified yet:** 0.9.3 on a phone (temperature feel, shoe rotation, fading reactions, must-pack limits).

## Codex's review of 0.9.3, fixed (2026-12-03)

- Codex (`gpt-6.2-sol`) reviewed v0.9.2..v0.9.3 and found 8 problems; each was checked against the code, confirmed,
  and fixed with a failing test first. Codex then reviewed the fixes twice more: 3 and then 3 findings, 5 fixed the
  same way and 1 declined (beam search, see [DECISIONS.md](DECISIONS.md), 2026-12-03).
- **Verified:** lint; 178 engine, 214 app, 34 proxy tests.
- **Not verified yet:** in the Simulator: the cold note with "Always cold", a stylist pick hidden by ✕ (and asking
  again), a carry-on trip in the cold with a pinned thin jacket ("pieces left at home"). Wears logged in 0.9.3 have
  no `loggedAt`; one logged for a day before the profile's date is still undone at full weight.

## FitMe Social planned (2026-12-03)

- Nadav wants a social network for fits as the next epic. The plan, his four decisions, and seven open questions
  are in [SOCIAL_PLAN.md](SOCIAL_PLAN.md); Codex reviewed the idea and the plan. **Nothing is built.**
- Answered so far: no comments for now; a few seed looks but not a requirement (S1 sends looks friend to friend as
  files instead); a backup moderator is only needed before public profiles (S4), with auto-hide on report and an
  automatic publishing pause covering the invite-only stage.
- **On hold (Nadav, 2026-12-03):** FitMe has no users yet, so the network waits. Don't start S1 unless he asks.
  The priority is making the current app better and getting its first users.

## Bags, hats, scarves and belts (2026-12-03)

- Nadav asked for more kinds of clothing: hats, jewelry, watches, scarves and bags. It's split in two steps
  ([ACCESSORIES_PLAN.md](ACCESSORIES_PLAN.md)); **step 1 is built**: bags, hats, scarves and belts ("extras").
  Step 2 (jewelry and watches) is not started; those still go under Other accessories and no outfit wears them.
- **What changed:** outfits come finished with at most one of each kind when it suits the clothes, the occasion and
  the weather (`Finishing` in the engine). The clothes, their score and their order are the same as before. The
  outfit's detail swaps an extra, takes it off or adds it back. Trips pack as few extras as finish the most days.
  The tagger files new photos under Hats, Scarves and Belts.
- **Reviewed with Codex** (`gpt-6.2-sol`): the plan (10 findings, most adopted; the two that weren't and why are in
  the plan), the code (12 findings, all fixed with tests), and the fixes twice (7 and then 2 more, all fixed with tests).
- **Verified:** lint; 241 engine, 231 app and 34 proxy tests; `make verify-release` (Release builds, no demo data). In the Simulator (iPhone 18 Pro, demo closet, screenshot
  stage): Today on a mild day (tote and belt) and a cold one (tote, beanie, scarf, belt); the outfit's detail with
  a bag swapped, taken off and added back; a trip's day cards and its packing list (Bags, Belts sections).
- **Not verified yet:**
  - **Real photos.** How well the camera cut-out and the tagger handle a belt, a scarf or a hat on a phone. This
    needs a real device and the tagging proxy.
  - In the Simulator: a dress with a jacket and a bag (the collage shrinks to fit; tested as numbers only), the
    closet's new sections and filter chips, "Outfits with this" on a bag, the item editor without Fit for a bag,
    "Bringing for sure" and "Add from closet" with an extra, and the capsule reviewer suggesting one.
  - A trip day is dressed for the middle of its range, so a beanie for a cold morning can be missed on a day that
    swings.
- **Demo closet:** the 8 extras have product photos (Higgsfield `gpt_image_2_6`, 6 credits, Nadav's go-ahead on
  2026-12-03), cut out on the Mac with the app's `SubjectMask` code, since the Simulator has no subject-lift model.
  Checked on Today in the Simulator.
- **Cut-outs of loops, fixed:** making those photos showed that a coiled belt kept a white disc inside it, and a
  tote the white between its handles. Apple's mask leaves that background out; the app's repair step
  (`SubjectMask.repaired`) filled it back in, so such an item was also measured as mostly white. The repair now
  leaves enclosed background out. Codex reviewed the fix and found that a pale print inside a dark item would be
  left out too; a hole is now told from a print by whether the background's own color shows in it. Checked on the
  8 demo photos on the Mac and by unit tests; not checked on a phone photo, and Codex has not seen that last change.
- **Noticed in review, already true before this work, left alone:** swapping a piece of clothing in an outfit
  opened from a stylist pick changes the ordinary suggestion with the same clothes, not the pick (an extras-only
  edit now changes both); a trip day already worn can still be
  swapped; undoing wears out of order can restore an older date; `like` learns twice if called twice; Today
  doesn't refresh when an item is only retagged or marked unavailable.

## Three bugs from Nadav's beta (2026-12-03)

Nadav sent two screenshots of Insights on FitMe β. Fixed:

- **A confirmation opened far from its button** ("Forget what FitMe learned?" appeared over the list, pointing at an
  unrelated row). Current iOS opens a confirmation as a popover from the view it's attached to, and all four in the
  app were attached to their whole screen. They now sit on their buttons: Forget (Insights), Delete item, Accept
  all (Inbox) and the camera's close button.
- **"Dark Grey with grey"**: color names got a capital on every word, in Insights and on the closet's color filter
  chips. Now "Dark grey" (`ColorFamily.title`).
- **A blank rectangle for trousers** under "Best next buy": SF Symbols has no trousers glyph, so a pair is drawn
  (`TrousersGlyph` in `ItemThumbnail`).
- **Verified:** lint; 234 app tests; in the Simulator, Forget and Delete item open from their buttons; the glyph
  was rendered to an image and looked at. **Not verified:** Accept all (needs drafts in the inbox) and the camera's
  close dialog (no camera in the Simulator); the gap card itself on a closet that has gaps.
- **"What are these icons, and pressing them does nothing"**, then **"I want actual clothing examples"** (Nadav,
  about "Best next buy"): every staple FitMe can suggest now has a real photo, shown on the card and in the
  outfits (`StaplePhotos`, `FitMe/Resources/Staples/gap-*.png`, in every build including Release). 16 are the demo
  closet's photos of the same pieces; 4 were generated (3 credits, Nadav's go-ahead). The card also pictures the
  owned pieces the suggestion goes with and opens up to three example outfits (`GapSuggestion.examples`,
  `GapViews.swift`).
  - **Verified:** lint; 246 engine and 235 app tests; `make verify-release`; the card and examples rendered to an
    image from a thinned demo closet. **Not opened in the Simulator**, because the full demo closet has nothing to
    suggest, so the tap and the sheet itself are unchecked on a device.
- **Your style** was planned here and then built the same day: see the next section.

## Your style (2026-12-03)

Nadav asked for a way to see and personalize what FitMe thinks he likes, said "Yes plan it", then asked for
everything to be finished while he was on a flight with no internet, consulting Codex where unsure. So this was
built without his review, and its open choices are his to revisit: the five questions at the end of
[STYLE_PLAN.md](STYLE_PLAN.md).

- **What it is:** Settings → Your style (at first also Closet → Insights → Your taste, and a one-time card on
  Today; since 2026-12-04 Settings is the only way in).
  - *What you told FitMe:* each color as a chip (tap once to love, twice to avoid, again to clear) with the number
    of pieces it applies to, and up to three styles.
  - *What FitMe learned:* each color pairing it ranks higher or lower, with a Remove and up to two of your saved or
    worn outfits in those colors; "Forget what FitMe learned" lives here now.
  - *Hidden outfits:* every outfit hidden with ✕ that can still be made, with Bring back.
- **The rule:** what you say changes the order of outfits, never their match score and never which are allowed.
  The plan has the decisions and why.
- **Codex (gpt-6.2-sol) reviewed it five times:** the plan, then the code four times. The code reviews found 11
  problems, then 7 in the fixes, then 3, then 2; all 23 were confirmed against the code and fixed, and the plan
  lists them. The last two fixes were not sent back for a sixth look.
  - Thirteen of the fixes have a test that was seen failing first: the score, the search, the trip, the cold day
    (twice), the three Today races, the three Undo cases, the two older-reaction cases.
  - The rest needed new API, so their tests were written with the fix: the stored hidden id, the limits on
    preferences, dated corrections, the swimwear toggle.
  - Two have no test of their own: the lookup of photos, and counting the old search out at the moment of an Undo
    (its test passes with or without that line; the reasoning is in the code comment).
- **Verified:**
  - `make lint`; 276 engine tests; 253 app tests (iPhone 18 Pro Max simulator); 34 proxy tests;
    `make verify-release`.
  - In the Simulator (iPhone 18 Pro, demo closet): the Today card opens the screen; marking Black avoided and Navy
    loved re-ran Today and the card went away; the Settings row and the Insights link open it; the forget dialog
    opens from its button (not confirmed); ✕ on Today listed the outfit under Hidden outfits; Remove took a
    learned pairing away; Bring back returned the outfit to Today without a relaunch; the choices survived a
    relaunch. With the second round of fixes in: ✕ then Undo on Today left the list where it was.
- **Not verified:**
  - Nothing of it on a phone. No one has judged whether the order it gives feels right: 6 points may be too
    gentle or too strong (question 1 in the plan).
  - Most of the Simulator check was made on earlier builds: the card, the chips, the Settings row and the forget
    dialog before any review fix; Remove, Bring back, the Insights link and the relaunch after the first round;
    ✕ then Undo after the second. The third round (Undo while a search runs, the cold day) is covered by tests
    only, and so are the trip fallback and the old-Undo guard.
  - "Forget what FitMe learned" was opened and cancelled, not confirmed, in the Simulator.
  - The view wiring for corrections (`onChange(of: correctedAt)` in `TodayView`) can't be unit tested; the key it
    depends on is. The fourth round (the injectable search) changed how Today searches and was not run in the
    Simulator afterwards; the app tests run the real search through it.
  - CI for these commits: not seen. Runs on `main` were waiting for a macOS runner (the run for `201f77e` passed
    lint and tests and then failed to get a runner for its deploy; the one for `0da5a72` was still queued after 45
    minutes). If a staging build is missing from TestFlight, rerun the latest with `gh run rerun <id> --failed`.
- **Seen on the way, not changed:** one ✕ on a four-piece outfit was enough for "Denim blue with white" to show
  as ranked lower, because four of its six pairs are that pairing. The learning counts a color pairing once per
  pair of pieces, not once per outfit. It worked this way before; Your style makes it visible and removable.
  Question 5 in the plan.

## Nadav's answers, and watches and jewelry (2026-12-03, later)

Nadav answered the open questions of Your style from his phone: one ✕ teaching a color pairing is fine as it is;
the tagger and editor should push for a real fit; taste should be asked in onboarding; and jewelry and watches are
next. He didn't follow the "strength" question, which is asked again under Next steps. Styles got no answer and stay.

- **Asking for taste (`495c540`, resume added after):** onboarding has a fifth step, "What do you like to wear?",
  between the weather and the first photos, with the editor from Your style. Each tap is saved as it's made; the
  button reads "Skip for now" until something is chosen. The one-time card on Today is gone. Someone who finished
  onboarding before this is never asked. A first run closed part way now goes on from the step it reached, instead
  of ending (that was true of the weather and closet steps before today too).
- **Real fit (`495c540`):** the tagging rubric says what slim, regular, relaxed and oversized look like in a photo
  and keeps "regular" for a plainly standard cut. The item editor shows Fit as four buttons with a line on what
  it's for. Shoes no longer have a fit. Pieces already in a closet keep the fit they have until edited, so the
  "fitted or relaxed" preference in Your style still waits.
- **Watches and jewelry (step 2 of [ACCESSORIES_PLAN.md](ACCESSORIES_PLAN.md)):**
  - Two closet categories and two more extras on an outfit, at most one of each. A sports watch for a run, a sports
    or outdoor watch for a hike or the beach, an everyday watch with a suit, and no jewelry suggested for sport, a
    hike or the beach.
  - A new field, Metal (gold, silver, rose gold, two-tone, none, or not sure). A piece with metal is never judged
    by the colors a photo measured on it. Jewelry follows the watch's metal as a preference, never a rule.
  - Trips pack them; the outfit's detail swaps, removes and adds them; the trip reviewer is told their metal.
  - Stored: `ItemRecord.metal` and `ItemTags.metal`, both optional. `StoreUpgradeTests` writes a store with the
    models as they were before and opens it with today's.
- **Today after an edit (older than watches, found by Codex):** Today's suggestions are made again when a piece
  is edited or sent to the laundry, also from an outfit's detail with Today still on screen. Before, they only
  noticed a piece added or removed. Wearing a piece still doesn't reshuffle the list. "Outfits with this" searches
  with the item as it is now, and an open outfit's detail follows its pieces.
- **Codex (gpt-6.2-sol) reviewed the plan and the code three times.** Plan: nine notes, adopted (the plan lists
  them, and what was dropped on its advice). Code: nine findings, then five in the fixes, then three in those. All
  17 were confirmed against the code and fixed; ACCESSORIES_PLAN lists them. The last three fixes (an outfit's
  detail left open while a piece is re-filed or goes to the laundry) were not sent back for a fourth look. The fixes for behaviour each have a test
  that was seen failing first; the new engine rules were written with their tests, and removing three of them at
  once made the tests fail.
- **Verified:**
  - `make lint`; 301 engine tests; 274 app tests (iPhone 18 Pro Max simulator); 34 proxy tests;
    `make verify-release`.
  - In the Simulator (iPhone 18 Pro): the onboarding step on a fresh install (Navy loved, the button changed to
    Continue, the next step opened); closing the app after the AI question and reopening it at the weather step;
    the Fit buttons in an item's editor. With five photo-less watches and jewelry
    added to a local copy of the demo closet (not committed): Today's cards with a watch and a chain, the caption
    "…, steel watch, and 1 more", the outfit's detail ("Steel watch · Silver · Smart casual"), the watch's swap
    options, the Watches and Jewelry chips in the closet, the Metal picker, and a trip day.
- **Not verified:**
  - Nothing on a phone. Above all: whether the camera cut-out keeps a watch or a thin chain, and what metal and
    formality the tagger gives real pieces. The tagging prompt changed (fit, metal, two categories) and was not run
    against Claude.
  - That the onboarding choice reaches Today was not followed past the step itself (it is saved through the same
    call as Your style, which was).
  - The packing list's sections and the trip wizard's "bring for sure" picker with watches were not opened.
  - Of the fixes from Codex's passes, two were run in the Simulator: the onboarding resume, and sending a sweater
    to the laundry from an open outfit's detail (Today dropped the outfit, and the detail replaced its Swap buttons
    with a line saying why). Not run: the closet's color filter with a watch, the metal-colored tile, re-filing a
    piece with its outfit open, and "Outfits with this" after an edit.
  - CI for these commits: not seen yet.
- **Demo closet (added after, with Nadav's OK):** three watches and two pieces of jewelry with generated photos
  (3.75 image credits). FitMe β's demo closet and the next store screenshots show them. The Simulator checks
  above were made before the photos existed, with grey tiles.
- **Seen on the way, not changed:** a trip's "19 pieces" counts the watch and the chain, though they're worn, not
  packed. And the jewelry tile without a photo is a plain diamond outline (there is no ring or necklace symbol).

## Fit in Your style, demo photos, and "avoid" (2026-12-03, last)

Nadav's second round of answers: yes to the photos; an outfit with an avoided color may still show near the top
when the rest of it is what the person likes; and build the fit preference "so I can set it and see that it
works", plan first.

- **Demo photos (`25141c2`):** the three demo watches and two pieces of jewelry have generated photos (3.75
  credits) and are in the demo closet.
- **"Avoid":** no change. It already works as he described; a test now holds it
  (`anOutfitWithAnAvoidedColorCanStillRankWellWhenTheRestIsLiked`).
- **Fit in Your style** (plan and Codex's review of it: [STYLE_PLAN.md](STYLE_PLAN.md)):
  - Your style has a Fit choice, Fitted or Relaxed, with how many pieces are tagged each way. It's in the
    onboarding step too.
  - Outfits cut the way you like come first. A suggestion it counted for says "Favored for its relaxed fit". The
    match shown never changes.
  - "Set the fit of your pieces" lists every piece of clothing with four buttons; taps are saved together on
    leaving.
  - A top and bottom both cut the way you like aren't ranked down for being all loose (or all slim), within the
    same 6 points.
  - Also fixed, found by Codex: a trip's cold-day fallback let stated colors (and now fit) pick a colder outfit.
- **Codex (gpt-6.2-sol):** reviewed the plan (five notes, all but one adopted) and the code twice: eight findings, then
  four in the fixes. All twelve were confirmed and fixed; STYLE_PLAN lists them. The last four fixes (the fit
  list's order on a new visit and its handling of a failed save) were not sent back.
- **Verified:**
  - `make lint`; 315 engine tests; 281 app tests (iPhone 18 Pro Max simulator); 34 proxy tests;
    `make verify-release`.
  - In the Simulator (iPhone 18 Pro, demo closet with its new photos): the Fit group with its counts; choosing
    Relaxed changed Today's first suggestion and put the line on the cards it counted for; the choice survived a
    relaunch; the fit list (tops first, four buttons per piece); two taps there changed its header to "28 of 42"
    without moving a row, and after leaving, Your style read "Relaxed · 9" and "28 of 42 are tagged Regular".
- **Not verified:**
  - Nothing on a phone, and not on a real closet, where most pieces say Regular. That is the test that matters:
    set the fit of your own pieces and judge the order.
  - The fit group in onboarding was not opened in the Simulator (it is the same editor).
  - A failed save of the fit list (the path that keeps the choices, puts the records back and shows a toast) has
    no test: a save can't be made to fail in a unit test. Its second Codex pass was about exactly that path.
  - The Simulator check was made before the last four fixes.
  - The cold-day trip fix is covered by a test only.

## UX review (2026-12-03, latest)

Nadav asked for the UX to be checked with Codex: clear, intuitive, not overwhelming. The findings, what was fixed
and what is proposed are in [UX_REVIEW.md](UX_REVIEW.md).

- **Main finding:** too much is asked before an outfit is shown. Five onboarding screens, then a Today whose first
  outfit was below the fold.
- **Fixed:** the location question after "Not now"; Today leading with an outfit; onboarding progress and Back;
  a visible switch for loved and avoided colors; the camera and review-list wording; trips with an empty closet;
  the unreadable Next button; the trip's and the packing list's counts; plainer words in the editor and Insights.
- **Proposed, not done:** eight changes to how the app is organized. The first, an outfit before the setup, would
  undo part of "taste is asked in onboarding"; Nadav said "not now" to it. The other seven haven't been put to
  him one by one.
- **Codex:** one UX review from 24 screenshots and the code, then a code review of the fixes (14 findings, all
  fixed and not sent back). Three of those fixes have tests written with them, not seen failing first: the weather
  after returning from Settings, a one-piece closet's message, and onboarding's Back agreeing with a relaunch.
- **Verified:**
  - `make lint`; 315 engine tests; 287 app tests (iPhone 18 Pro Max simulator); 34 proxy tests;
    `make verify-release`.
  - In the Simulator: a fresh install through the first run (progress bar, Back, the new AI buttons, the color
    switch with Navy loved and Yellow avoided, "Add your first clothes"); Today after "Not now" with no location
    question and only the add-clothes card; with the demo closet, the weather card's "Use my location", the
    one-line conditions with Change, and an outfit on screen at once.
- **Not verified:**
  - Nothing on a phone. "Open Settings" and coming back with location on are covered by a test of the model only.
  - The capture flow's new wording was not seen on screen (no camera in the Simulator).
  - The fixes from Codex's code review were made after the Simulator walk, except that Today was looked at again.
  - Whether any of this helps a real new user. Nobody outside has tried the app.

## New app icon (2026-12-04)

Nadav: "Work on the app logo, make it more pop and modern. Consult with codex if needed."

- **What changed:** the icon is a bold cream hanger on a warm orange gradient, and its hook closes into a ring, so
  it also reads as a head over shoulders. It replaces Apple's thin `hanger` symbol on navy-brown.
  - Dark and tinted appearances are new (`icon-1024-dark.png`, `icon-1024-tinted.png` in each `.appiconset`).
  - FitMe β is a solid hanger on blue with a β cut through it.
  - The welcome screen shows the logo (`Logo.imageset`; size and corner in `Theme`).
  - `make icons` redraws all of it from `scripts/make-app-icons.swift`. Change the script, never the PNGs.
- **How it got here:** eighteen candidates, with Codex (gpt-6.2-sol) proposing directions and judging contact
  sheets. Codex and Claude picked a T-shirt with a check, and that shipped first (`7833c76`). Shown both, Nadav
  chose the hanger. Both entries are in [DECISIONS.md](DECISIONS.md).
- **Codex's code reviews:** three findings, all fixed. The beta icon was identical to production when tinted (now
  a solid body with a β); the logo's corner radius was hard-coded in the view; and nothing guarded the first fix,
  so the generator now refuses to write icons when the two tinted ones differ in under 2% of their pixels (they
  differ in 3.5%; the refusal was seen by feeding it the same icon twice).
- **Verified:** `make lint test` and `make verify-release` pass. In the Simulator (iPhone 18 Pro), a Debug and a
  Release build side by side show the blue and the orange icon on the home screen, and a fresh install shows the
  logo on the welcome screen.
- **Not verified:**
  - Nothing on a phone, and not the dark or tinted home screen anywhere: the Simulator's home screen was left in
    its default look. The dark and tinted files were only looked at as images.
  - That App Store Connect accepts the new icon set. The staging upload from this push is the first test.

## Your style's editor, redone (2026-12-04)

Nadav, from FitMe β with two screenshots: "I dont think this part is very ux. Dont like all those buttons, and what
does the 5/10 mean on the fitted relaxed. Think through this again."

- **What changed** (Your style → "What you told FitMe", and the same editor in onboarding):
  - Colors: a palette of swatches under a Love / Avoid switch, no counts. Colors that aren't in the closet fold
    behind "Colors not in your closet yet".
  - Styles: one row that opens a list, each style with a line on what it means; up to three.
  - Fit: Fitted / No preference / Relaxed. The numbers are gone from the buttons. Under "Set the fit of your
    pieces" it says "30 of 42 are still marked Regular, the default".
  - The reasons are in [DECISIONS.md](DECISIONS.md); the code map is at the end of [STYLE_PLAN.md](STYLE_PLAN.md).
- **With Codex (gpt-6.2-sol):** it saw Nadav's screenshots and the proposal before anything was built, and kept
  the Love / Avoid switch where the proposal had a menu on every swatch. Its code review had four findings, all
  fixed: a second quick tap in the styles list could undo the first (the binding now reads what is stored); the
  fold line couldn't fold while a color under it was marked (it is a plain heading then); the fit choice didn't
  grow at the largest text sizes (it is a menu there); and the styles row had no steady VoiceOver label.
- **Verified:** `make lint test` and `make verify-release` pass. In the Simulator (iPhone 18 Pro): light and dark,
  loving and avoiding colors, the styles list up to its limit of three, the fit choice, the onboarding step with
  an empty closet (all twenty colors), and the largest accessibility text size.
- **Not verified:**
  - Nothing on a phone, and not with VoiceOver on.
  - The fixes from Codex's code review weren't sent back for a second pass. They were looked at in the Simulator
    (the largest text size, and the fold line turning into a heading once Pink was loved), not with VoiceOver.
  - The tests were written with the code, not seen failing first.
  - Whether Nadav finds it better. If the palette still feels like too much, the next step would be showing only
    what's chosen, with one "Add a color" row.

## One way to Your style (2026-12-04)

Nadav: two ways to the same screen, from the Closet and from Settings, "which is weird".

- **What changed:** the Your style card at the bottom of Closet → Insights is gone. Settings → Your style is the
  only way in, and the line under that row says what's there ("1 color you love, 2 you avoid · classic, minimal").
  `ClosetRoute.style` is removed; `YourStyleSection` is new. Why Settings: [DECISIONS.md](DECISIONS.md).
- **Verified:** `make lint test` and `make verify-release` pass. In the Simulator, Settings shows the row with
  "1 color you love, 2 you avoid · classic, minimal" under it and opens Your style; Insights ends at "Resting in
  the closet", with no link.
- **Codex's review:** two findings, both fixed and not sent back: Settings rebuilt every piece of the closet to
  count hidden outfits (it now counts from ids, and only when something is hidden), and the roadmap and style plan
  still described the old ways in.
- **Not verified:** nothing on a phone. The count fix was run through the tests, not looked at again on screen.

## Insights lost its place on the way back (2026-12-04)

Nadav's screen recording on FitMe β: Closet → Insights, open a piece, go back. The page came back blank, or on
another section, then jumped.

- **Cause:** `.task(id:)` runs again whenever the screen comes back into view. `InsightsModel.analyze` set the state
  to `.analyzing` first, so the page shrank to the spinner and the scroll position was lost.
- **Fix:** the same closet isn't analyzed again; a changed one keeps the last insights up while the new ones are
  worked out (gap cards can't be opened meanwhile); a late, older analysis is dropped. Details and the reasons for
  comparing wear and for `State` not being Equatable: [DECISIONS.md](DECISIONS.md).
- **Tests:** `InsightsModelTests` takes an injectable analysis (`InsightsModel.Analysis`) that counts calls and can
  be held at its start. The same-closet test failed against the old code; the rename test was seen failing with
  `State: Equatable` put back. The other new tests were written with the fix.
- **Verified:** `make lint test` and `make verify-release` pass. In the Simulator, before/after screen recordings:
  coming back from the camel quarter-zip lands on the same spot, with no blank page.
- **Codex:** two passes. The first found that wear changes the analysis, a race with an older analysis, the rename
  case, the stale gap cards and two timing-dependent tests; the second found a test that would hang rather than
  fail, a false change when two same-named pieces swap order, and no test for the rename. All fixed; the fixes
  after the second pass were not sent back.
- **Not verified:** on a phone. Editing, deleting or wearing a piece and coming back was covered by tests only.
- **Seen in passing, not changed:** Today runs its search again each time its tab comes back into view
  (`TodayRefreshKey` task). The suggestions stay on screen, but the stylist's picks are cleared. Not seen on
  screen; asked Nadav whether to fix it.
- **TestFlight:** runs 47230141451 and 47231260870 deployed, so FitMe β has the hanger icon, the redesigned Your
  style and the Settings-only entry. This fix goes up with its own push.

## A trip a day early abroad (2026-12-04)

Nadav, on day 2 of Milan (planned at home for December 3 to 6): the trip read "Dec 2 – 5", and "Today in Milan"
showed day 3's outfit.

- **Cause:** trip days were kept as midnight in the planning time zone. Midnight in Israel is 11 pm the day before
  in Milan, so every date and "today" slid one day.
- **Fix:** days are kept at noon on their dates; trips saved before are repaired when they're read (nearest
  midnight, then noon). "Wear this" and the weather lookup compare by date. Why noon and its limit (12 hours from
  where the trip was planned): [DECISIONS.md](DECISIONS.md).
- **Tests:** `aTripPlannedAtHomeKeepsItsDatesAbroad` (Jerusalem → Rome) failed first with the old code: days 2 to 5,
  and the wrong day for December 4. `tripsKeptAtMidnightReadOnTheirOwnDates` (an old trip opened in Milan, saved
  and read back at home) was written with the fix. Two existing assertions now expect noon.
- **Verified:** `make lint test` and `make verify-release` pass.
- **Codex's review (after the push, so a second commit):** five findings beyond a lint error already fixed. A trip
  edited abroad re-anchored to the new time zone (kept now), old days rounded by elapsed time went wrong on a day
  the clocks change (by the wall clock now), a morning "Wear this" was stamped in the future (now the tap's time),
  and the last forecast day at noon wasn't tested (it is). Each new test was seen failing first. Left: the trips'
  sort column keeps an old trip's midnight until it's saved again. The fixes were not sent back to Codex.
- **Not verified:** nothing on screen. The Simulator wasn't run in another time zone; the tests use explicit
  calendars. Nadav's own trip is repaired only once FitMe β has this build.

## A photo of you in what you wore (2026-12-04)

Nadav's request: keep a picture of himself in a fit after wearing it, and see it again, like a two-image carousel,
when the outfit is suggested.

- **What's built:** `WearEntry.photo`; `OutfitLook` (flat-lay and photo as two pages, with dots, "You, Dec 4" on
  the photo, and a full-screen view) on Today's cards, Saved, Saved → Worn, trip outfit cards and the outfit
  detail; `WearPhotoButton` ("Add a photo of you", then "Your photo" with Replace and Remove) wherever a wear is at
  hand, a trip's worn outfits included, so photos can be added to days already worn. Design and privacy:
  [DECISIONS.md](DECISIONS.md).
- **Also changed:** the camera permission text (it now says the camera also takes a photo of you), the privacy
  policy (`site/privacy.html`) and [APP_PRIVACY.md](APP_PRIVACY.md). The App Privacy answers don't change: the
  photo never leaves the device.
- **Tests:** `WearPhotoTests` (kept, replaced and removed in a store on disk reopened between steps; gone with the
  wear; Undo leaves a wear with a photo; the latest photo of an outfit, whatever extras; the caption; a sideways
  photo from a file and from the camera kept upright and smaller; a non-image refused) and
  `TripModelTests.thePlanKeepsTheWearItLogged`.
- **Verified:** `make lint test` and `make verify-release` pass. In the Simulator with a stand-in picture from the
  library: Wear this → Add a photo of you → the card gets two pages; the photo survives a relaunch; the worn row,
  the outfit detail, the full-screen view, Replace (the new picture shows at once) and the "Didn't wear it?"
  question all work. The Simulator's store, made before `photo`, `photoAddedAt` and `wearID` existed, opened with
  each of them added: the upgrade of an existing closet works there.
- **Codex:** two passes, 12 and 6 findings. Fixed: the trip card's control could attach to another wear of the same
  outfit that day (wears now have ids, and every control acts on the wear its card shows); a slow import could
  overwrite a newer choice; Undo could delete a photo unasked; a failed save looked like a success; a replaced
  photo of the same size showed the old one; each card read every old photo to pick one; a wear whose pieces were
  deleted hid its photo for good; the camera encoded full size on the main thread; VoiceOver had no way to the
  second page; the wording promised more than backups allow; the orientation test didn't test orientation. The
  second pass's fixes were not sent back.
- **Left as is, from Codex:** a failed save while taking a wear back is only logged, like every other change the
  recorder makes; the photo can show in the app switcher's snapshot, like any photo app's.
- **Not verified:** the camera (the Simulator has none), anything on a phone, a real portrait photo, a trip card
  with a worn outfit on screen (the Simulator's trip hasn't started), dark mode, VoiceOver, and the largest text
  sizes.

## Studio photos (2026-12-05)

Nadav: "Scan of the clothes photos must be better. Every image should look like studio picture after ingestion so it
looks good in the fit collage ... the user should just be able to post a simple photo without any planning and the
upload should show it clean." Critical for him. He chose an AI redraw plus a phone cleanup, new photos only, 100 a
month per device and 500 a day across everyone. Planned here and with Codex; built by an Opus builder over eight
rounds; every round read here and reviewed by Codex (seven passes). Decisions: DECISIONS 2026-12-05.

- **Phone pass** (`ImagePipeline`, `PhotoCorrection`, `SubjectInstances`, `SubjectMask`, `ImagePipeline+Turning`):
  white balance and exposure from the whitest neutral background; Vision instances (byte masks), the piece chosen by
  Claude's box (everything mostly inside it, so a pair of shoes stays two shoes), or before tagging the likeliest
  thing and those like it; turned upright by tagging's new `turn` (0/90/180/270); small tilts straightened (real
  cutouts only); when what was lifted fills Claude's box and spills past it (the bed), the phone version is the
  corrected photo cropped to the box. Without Vision (the Simulator), a standalone plain-background mode.
- **Redraw** (`StudioService`, `StudioPhotoMaker`, `StudioFidelity`, proxy `src/studio.ts`): after tagging, the
  cutout on white or #9A9A9A (by lightness), or the photo cropped to Claude's unpadded box, goes to `/v1/studio` →
  Gemini (`gemini-nano-banana-2.1`, Interactions API, per Google's docs; not yet called for real). Back on the phone:
  cut out again, color-checked against what was sent, shown, with the phone version kept. One shared limit of three
  at a time; a job is re-checked before it starts and right before each send (still wanted, then consent).
- **Storage:** `ItemRecord` and `CaptureDraft` gained `originalCutout`, `studioCutout`, `studioSource`,
  `studioSourceIsCrop`, `studioState` (all optional, lightweight migration, tested from a pre-upgrade store). A
  redraw arriving after Add to closet lands on the piece; pending at launch becomes failed.
- **Permission:** a separate studio permission, needs "Use Claude" on; Settings switch; privacy page and APP_PRIVACY
  say what's sent (only the area around the piece) and when (when added, and on Make a studio photo).
- **Copy:** the inbox tip is now "One piece per photo. FitMe cleans up the light and background."
- **Verified:** `make lint test` (engine 362, proxy 104, app 545) and `make verify-release` on my runs; the phone
  pass on Nadav's three photos in a local Mac harness with real Vision and hand-given boxes (nothing sent): biker
  jacket cut out and collar up; cream shearling as the brightened crop (Vision lifted the bed); striped sweatshirt
  cut out but with part of the pillow. The builder saw the permission, the switch, retry and Settings in the
  Simulator with the canned staging redraw.
- **Not verified:** a real Gemini call (quality, timing, refusals, reply shape); Claude's `turn` answer; Vision's
  multi-instance masks and memory on a phone; the last rounds in the Simulator; dark mode, VoiceOver.
- **Thresholds are first guesses** from three photos: crop-instead-of-cutout when coverage > 0.8 and spill ≥ 0.1
  (the shearling measured 0.15), largest crop 0.85 of the photo, the color tolerances.
- **Declined from Codex (known):** refunding a studio use to the month it was charged across a month boundary;
  settling quota when Cloudflare cancels a request after the app disconnects; reading the proxy body with a
  streaming size limit (it buffers before the 2 MB check); repairing Vision masks with the stricter studio keying;
  a worn belt (Vision lifting the whole wearer, a tiny box) keeping the wearer as its thumbnail.
- **Setup:** Nadav set `GOOGLE_API_KEY` on the staging Worker himself. Production needs it too, and a production
  proxy deploy, both after he's happy with staging.

## Ingestion end to end: the runner and Claude's check (2026-12-05, evening)

Nadav, after his worn grey jeans (sunny Milan) came back "Couldn't make a studio photo": "the app is currently broken.
Make sure this feature works end to end, verify with multiple types of photos ... from phone to proxy to google and
back to the phone ... the closet ingestion is the biggest pain right now", then "Do as many fixes as you need until
you get it right. Dont rush it". Planned with Codex (sol) each round; built by an Opus builder; every round read here
and reviewed by Codex. This session ran on Opus.

- **Diagnosis of the jeans:** Google drew them right; the phone's correction had made them near-white and blue
  (sunlit pavement taken as white, exposure ×1.5, blue gain 2.14), so the color check refused the faithful drawing.
- **The ingestion runner** (`make ingestion-run`, `scripts/ingestion-runner/`, commit 2c0beff): a macOS tool that runs
  the app's own pipeline (Vision on the Mac, Claude tagging and the redraw through the staging proxy, the cutout and
  checks) on a folder of photos, and writes per-photo images, `report.md`, `report.json` and a contact sheet outside
  the repo. `--replay` re-runs local stages on saved tags and drawings; `--rejudge` asks only the judge again
  (staging-only judge path). Staging's allowance without App Attest is 150 tags / 100 studio a month for it.
- **The test set** (private, scratchpad only, never committed): 12 generated everyday-photo shots (worn, mirror
  selfies, beds, floors, hangers, a chair, a door hook, a dark closet, sun, lamps), Nadav's 4 real photos, 2 shop
  photos; `manifest.json` names the intended piece and its true colors. Plus a color set with known true colors.
- **Baseline (today's app before the fixes):** Google drew 12 of 15 right; the app accepted 4. Causes: the palette
  check (contaminated references: wearer, sheet, chair; shading split into clusters), the light correction on bright
  photos, and phone versions that keep the bed or the wearer.
- **Round 2 (this commit):** the proxy's `/v1/studio` now, when the app sends `check: true`, asks Claude (the allowed
  model, fixed prompt, structured output, no tools, no logging of bodies, its own deadline inside the app's 90 s, the
  daily token cap checked before anything is drawn) whether Google's drawing is the same piece as the exact upload:
  color within relighting, pattern and scale, construction, shoe count. The app refuses a drawing judged different
  (or a judge that's unavailable) before cutting it out; the old "missing" and "share" palette checks are gone, "adds
  a color" is only logged. PhotoCorrection: no exposure lift past highlight headroom, and the channel-gain spread is
  capped at 1.2 unless the reference is clearly neutral and bright.
- **Results (live, 18 photos):** 15 of 16 drawings accepted (was 4 of 15); the one refused had really dropped a
  pocket; four made-up wrong drawings (pocket removed, stripes doubled, a boot removed, recolored) all refused. The
  jeans' phone version is grey. Judge: 1-3 s, about 3,450 tokens a call.
- **Consent:** the studio question, the Settings switch and the privacy texts now name Claude's check; a yes given
  before it is asked again (new key `studioConsentWithCheck`), a no stays a no.
- **Staging proxy** deployed (version `c1271ed9-65ff-4dd4-b2a6-4b0b1f83fcfc`). **Production must be deployed before
  any release carrying this app** (RELEASE_PROCESS now says the proxy goes first): the production proxy refuses
  `check` and every studio photo would fail. Not done; needs Nadav's go-ahead.
- **Still wrong, next (round 3):** the striped sweatshirt's wide neck drawn as a crew neck and passed by the judge
  (tagging said `crew`); a lamp cast kept (beige chinos drawn mustard); stored colors still come from the phone
  version, which can hold the sheet or the wearer; the phone fallback keeps beds and wearers.
- **Not verified:** a phone with Vision; the re-ask screens in the Simulator; a live judge timeout; the new CI step.
- **Round 3 (necklines, colors, lamp casts):**
  - Necklines: the striped sweatshirt's real problem is the turn. The photo is crumpled and diagonal, tagging's turn
    varies (90, 90, 0), and the upload reaches Gemini sideways, hem where the neck should be. Experiments on a frozen
    upload: no label kept the wide neck 0/3, a correct `boat` label 2/3. Kept the neckline word and added a geometry
    line (width against the shoulders, depth, band). Tagging now says `unknown` for a folded or hidden neckline, and
    the name carries a neckline only when it's clearly visible. The judge compares neckline width and depth; the
    crew-neck drawing of the sweatshirt is now refused (it was accepted in round 2).
  - The name stays in the redraw prompt: "Khaki chinos" kept a lamp-lit pair khaki; without it, ochre.
  - Lettering printed on a piece is kept by the redraw and compared by the judge; text in an image is never obeyed.
  - Stored colors: measured, not changed (`colors.md`): the studio palette's family differed in 7 of 14, some
    better (light jeans as denim, the flannel as red and black), some worse (a dark green measured as charcoal by
    the engine's family mapping). Decision: keep the phone palette.
  - Lamp casts: a prompt line asking for neutral daylight didn't help (the cast is already in the upload); it
    needs a phone-side fix. Not adopted.
  - Live: 14 of 16 kept, both refusals right (a dropped pocket, the crew neck).
  - Staging proxy `4ef7ba7e-8c11-47d8-8d40-9875d3013b53`; staging allowance without App Attest 300/300 a month.
- **Round 4 (turn, lamp cast):**
  - The studio upload now takes tagging's turn only when it's 180; the phone version keeps the full turn. Gemini
    stood up every sideways or wrongly turned upload (8 of 8); tagging's 90/270 is unreliable (a sideways jacket
    read 90 where 270 is right, 2 of 2; the sweatshirt 90, 90, 0). Upside down, the redraw drew a biker jacket
    longer, so 180 is kept. The sweatshirt is now kept with a wide neck and its navy band (drawn a little cropped).
  - Lamp cast on the phone: not adopted. A Planckian-locus prototype turned a lamp-lit white shirt mustard, not
    white (the blue channel is crushed, sRGB 7-26), and a mustard sheet in daylight measures like a lamp-lit white
    sheet (3096 K +0.011 vs 2950 K +0.012), so no gate can tell them apart. Known limitation: a strong lamp cast
    with nothing neutral in view stays (the beige chinos drawn ochre).
  - Live: 14 of 15 kept, the refusal right (a dropped pocket). The worn flannel close-up became ineligible: its box
    measured 0.852 of the photo against the 0.85 rule (0.850 in round 3).
  - Known, not fixed: the phone version still takes the full turn, so a sideways jacket tagged 90 for 270 shows
    upside down in the closet when its redraw doesn't land. Runner: two Codex P2s about legacy replays (fields of an
    older drawing reused after a byte-identical phone replay; colors.md showing an earlier palette without its photo).
- **Simulator pass against staging (2026-12-05):** the studio consent asked again with the Claude wording; Claude
  tagged 3 of 3; the hoodie's and the jeans' studio photos landed; Studio / Your photo and Add to closet worked. Found:
  the white tee shot close up got no studio photo and no word why (the 85% rule), and the jeans' studio cutout made
  without Vision had small square holes where pale spots matched the white background.
- **Round 5 (close-ups, spots, dark-color names):**
  - A close-up (box over 85% of the photo) is never sent on its own. It now says why: "Too close for a studio photo.
    Retake it with the whole piece and a little space around it." When Vision cut out a single whole piece (low
    spill against the upload box, at most one frame edge touched and briefly, repair added at most 10%) and Vision's
    face and upper-body detectors both answered and found nobody, the cutout is kept and the owner can send it with
    Make a studio photo ("Shot close up, so it wasn't sent for a studio photo on its own."). New `StudioState.tooClose`.
  - Studio cutouts without Vision: after the closing, a hole is filled unless at least 40% of it is within 6 levels
    of the drawn background (a real opening shows it; fabric spots don't). The jeans went from 36 holes to 1; the
    tote's handle gaps and the biker's buckle stayed open.
  - Display names only: a dark color the engine calls neutral (L < 0.45, C >= 0.020, C/L >= 0.09) is named by hue:
    navy #191D28 shows as navy, #26382B as dark green. Closet filters use it; scoring and learning don't.
  - Known, declined or left: a wide opening showing shaded (not flat) background on the no-Vision path is filled; a
    tagger-box-sized Vision mask of a sheet could still be offered for a manual send (never automatic); a dark green
    whose chroma crosses 0.035 flips from green to olive in the label. An older build reading `tooClose` from the
    store is untested (rollback across this build).
  - Not verified: the close-up button and the people detectors on a real phone (unit tests with injected Vision only).
- **Next:** Nadav tests on FitMe β with his own photos (the staging proxy already has everything). The production
  proxy deploy waits for the next release (it needs the judge before an app that sends `check: true`).
- **None of rounds 1 to 5 reached FitMe β at first.** Every push from 2777929 to 4cbc95d failed CI at
  `make build-runner`: CI's Xcode 26.6 couldn't infer a `compactMap` closure's type in
  `scripts/ingestion-runner/ContactSheet.swift`, which this Mac's Xcode 27.2 accepts, so the deploy job was skipped
  each time. Nadav's two worn photos (the grey jeans, grey sweatpants) failed on the morning build (2c0beff), with
  the old palette check. Fixed by naming the closure's return type. Lesson: after a push, check `gh run list` before
  saying a build is on its way; a local pass doesn't prove CI's older Xcode accepts the code.
- **On a real iPhone (2026-12-07):** on FitMe β build 127 (bf5623b), Nadav retried and reported "Worked": both
  the worn grey jeans and the worn grey sweatpants got a studio photo. Still unverified: the close-up button with the
  phone's own people detectors, and a wider set of his photos.

## Studio tuning on real redraws (2026-12-05, later)

The first real redraws (staging proxy, Nadav's key, his three photos, Simulator without Vision): the biker jacket
came out right; the cream shearling had holes where its white highlights were; the striped sweatshirt's wide neck
with a navy band was drawn as a funnel neck. Nadav: "Yes" to a tuning round. Planned here and with Codex (sol), built
by the same Opus builder in six rounds, each read here; Codex reviewed the plan and the whole diff after rounds
two, four, five and six. 13 redraws in all on his key (about 52 cents). This session ran on Opus.

- **Why the holes:** the app asked for white. The cream was measured from the photo crop (no Vision in the
  Simulator), bed and shadows included: lightness 0.815, under the 0.85 cutoff for gray. Gemini drew what was asked.
- **Background:** gray now from OKLab lightness 0.78 (was 0.85), and the gray is #808080 (was #9A9A9A), so the
  lightest piece put on it stays clear of the background. The drawing's border is measured before anything is cut
  out: a background other than the one asked for (beyond 24 levels, or less than 90% of the border plain) fails
  closed as `backgroundChanged`, and the phone version stays. A log line (numbers only) says what was asked and drawn.
- **Cracks:** on gray, the cream's creases, zips and collar edge keyed out as thin cracks. A studio cutout cut out by
  the plain-background keying (no Vision) is closed with a 0.6% radius (6 px at 1024): narrower gaps with piece on
  both sides fill, wider ones (arm to body, the neckline, a handle) stay. Not on the Vision path, where a real narrow
  slit should stay open.
- **Vision repair of a studio drawing** stays on the photo keying (tolerance 40, shadow depth 80). A stricter
  repair was tried this round and dropped after Codex's last review: it filled openings (a buckle) where only shaded
  background shows, and with light pieces on gray it's no longer needed.
- **Neckline:** tagging returns a `neckline` from a fixed set (crew, scoop, boat, vee, square, mock, turtleneck,
  shirtCollar, lapel, hood, cowl, offShoulder, halter, strapless, none, unknown), kept with the studio source
  (`studioNeckline`, optional) through Add to closet, retry and Undo. The proxy turns it into one fixed sentence;
  never free text. The clothing prompt also says to keep the neckline's width and depth, the collar, closure, cuffs,
  hem and length, and not to invent a style for a folded part.
- **Results after the round:** sweatshirt keeps its wide neck (the band a little taller than his); shearling on gray,
  whole, no holes or cracks (a couple of faint gray specks at the collar's top edge); biker jacket unchanged.
- **Staging proxy:** deployed (version `ee481558-84d4-418b-9151-c8447bb56fb5`).
- **Production proxy deployed** on Nadav's go-ahead (version `fe5b42db-7560-4200-905d-7b193f8d7ee8`, from `ccda167`),
  with studio photos and the chat. He set `GOOGLE_API_KEY` on production himself. It serves challenges and refuses a
  malformed studio body. **Not verified: a real redraw through production.** Production takes only attested
  iPhones, and `wrangler dev --remote` can't run the SQLite Durable Objects, so no test call was made. Nadav chose to
  verify it with the first studio photo from the next release (not opening production to unattested calls).
- **Known and accepted (Codex):** a cream piece with a wide mid-gray part (a gray placket) cut out without Vision may
  lose that part on #808080, and a crop source is checked only for added colors; a gap under about 13 px in a studio
  drawing cut out without Vision (a buckle's slit) fills; a piece drawn within 6 px of the image edge, cut out
  without Vision, may keep a strip of background to that edge (the prompt asks for space around it); a cream piece (about #BFBAB0) on a gray drawn near the top of the accepted
  range is within the Vision repair's tolerance, so a sleeve Vision clipped stays clipped (no worse than before); a
  mid-gray piece photographed on a light-gray sheet may be sent for gray (the crop's colors include the sheet) and,
  without Vision, come back as no piece, which keeps the phone version and costs one redraw.
- **Not verified:** a phone with Vision; a gray drawing on the Vision path; a refused drawing seen live; dark mode.
- **Checks:** `make lint test` (engine 362, proxy 122, app suites green) and `make verify-release`.

## Today's weather label (2026-12-05)

Nadav in Milan: Today said "-2° now", the Weather app 3°. Not a bug in the numbers: "-2° now" was Open-Meteo's
feels-like (-1.9°; air 0.5°, 90% humidity), shown without the word "feels"; and Open-Meteo read Milan about 2.5°
colder than Apple that morning. He chose the label fix over switching to WeatherKit. The card now reads
"1° now · feels -2°" (air temperature from Open-Meteo's `temperature_2m`, "Feels -2° now" when it's missing).
Outfits still dress for the feels-like. Checked in the Simulator ("19° now · feels 18°" on the demo forecast);
not on his phone. Commit cf0330d.

## Changing the bag during a trip (2026-12-04)

Nadav: "Buying things in the middle of a trip and want to use them instead of what was packed, as of now the app is
not built for changing fits during trip." His answers: add both ways, "but I dont want to automatically change all
the looks"; "Soonest day it fits, but ... Dont force it", and be able to add later, including "something I didnt buy
but packed"; Check before you buy keeps judging against the whole closet. Planned here and with Codex (sol), built by
an Opus builder in three rounds, each reviewed line by line here and once by Codex. This session ran on Opus.

- **What's built (only while a trip is on; before it, edits replan as they always did):**
  - Adding to the bag (Add from closet, the stylist's suggestions, a purchase) changes no outfit. The piece is ticked
    and waits under **New in your bag** (`TripDetails.wearSoon`) with the soonest unworn slot from today on that a
    good outfit from the bag with it dresses: **Use this outfit** (that slot only, checked again on tap), **Another
    day**, **Not now**. **Wear it soon** on a packing-list row puts any packed piece there.
  - **Bought something** (trip menu, and under Today's outfits) opens Check before you buy for the trip; Bought it
    adds to the closet and the bag. From the Closet while a trip is on, a button offers "Add to your <trip> bag".
    `boughtOnTrip` gives them a packing-list section and keeps them out of `packedUnworn`.
  - **Take out of the bag** (the mid-trip name for Leave at home) redoes only unworn slots from today on that wore
    the piece. If every good outfit breaks a laundry limit, it takes the one that breaks them least and the slot is
    marked "Repeats a top" (as the packer does). The headline's outfit count follows the bag.
  - Worn outfits can't be swapped (Swap is hidden), and a swap judges its warmth again.
  - Engine: `TripInProgress.swift` (`soonestSlot`, `outfit(forSlot:)`, `redressed`, `closetCouldDress`,
    `outfitCount`); app: `TripDetails+DuringTheTrip.swift`, `TripPlanner+DuringTheTrip.swift`, `WearSoonCard`.
- **Verified:** `make lint test` (engine 360, proxy 75, app all passing) and `make verify-release`, run here after
  each round. In the Simulator, with the demo Lisbon trip started the day before (a temporary edit to
  `ScreenshotStage`, reverted): buying from the Closet's Check before you buy and "Add to your Lisbon bag"; the "New
  in your bag" card ("Wear it today · Casual"); the count going 19 → 20 pieces and 114 → 162 outfits, then down
  after taking a piece out; "Take out of the bag" and its toast; taking out today's top dressing today again with a
  repeat. The builder also saw Use this outfit, Another day, Not now, Wear it soon and Bought something from the
  trip.
- **Found in the Simulator and fixed:** the first version left today bare after taking out its top on a no-laundry
  trip (every other top was planned elsewhere), and said the bag had nothing.
- **Codex's review of the pushed commit (9c61108) and the fixes after it** (the first push went out after Codex had
  reviewed only the first round; Nadav asked, and every round now gets one): pieces under New in your bag are never
  put into a day automatically (they were by the stylist's Apply), except on a day that already wore them; a day
  colder than the closet can dress keeps the warmest the bag has, marked too cold, instead of going bare; a bought
  piece stays bought when taken out; Wear it soon and Not now roll back when the save fails. Declined: moving the
  slot search off the main actor and sharing one closet search for an uncovered day (milliseconds), re-checking the
  trip's phase when a purchase is added past midnight on its last day, and a different note for an uncovered day when
  a pending piece in the bag could dress it (its card offers that day).
- **Not verified:** on a phone; the "No other day works" and "Nothing in your bag goes with it yet" states, the
  "Your days changed" re-offer, Undo of Use this outfit, a failed save (tests only); dark mode, VoiceOver.
- **Left out on purpose:** Edit trip during a trip still repacks from the whole closet and can move worn outfits when
  dates change. It's on the roadmap as its own piece.

## Check before you buy (2026-12-04)

Nadav: "When in store, have a consultant which I can use to take a picture of an item that I am looking at and see
how it will fit with the rest of my closet." Planned here and with Codex, written by a fresh Opus builder in three
rounds, each read by the planner and reviewed by Codex. This session ran on Opus for it (the Fable limit ran out).

- **What's built:** Closet → + → **Check before you buy**, a sheet. A photo (camera or library) is cut out and
  measured on the phone, read by the tagger (`.tag`, the same request and allowance as adding clothes; no proxy
  change), cropped, then judged by the engine against the closet with no second Claude call
  (`ClosetAnalyzer.baseline(for:)` once per closet, `consider(_:baseline:)` per piece; `PurchaseCheck.swift`).
  The result: a verdict in plain words (`StoreCheckVerdict`), up to three outfits with the piece, **Edit
  details**, **Bought it** (adds an `ItemRecord` with photo, cutout, colors, tags and fingerprint; a photo already
  in the closet or the inbox adds nothing) and **Check another**. When Claude can't read it: **Fill in yourself**.
  Nothing is stored unless it's bought.
- **The engine's rules:** new outfits are looks on typical days the closet can't already make, and not with an
  owned piece that plays the same part in its place (a copy with a fresh id would otherwise make every look new);
  for a layer, a look made wearable on a day it couldn't be. Extras make no new outfits; they get a share of the
  closet's looks they finish. "Plays the same part" is stricter than Insights' `owns`: same category, pattern and
  statement flag, formality and warmth within 1, and colors compared in lightness and hue separately (shop light
  changes lightness). `analyze` was refactored onto the baseline; its output is pinned by a test with the old
  engine's numbers.
- **Timing (release build, demo closet of 63):** baseline 0.42 s, one piece 7 to 34 ms.
- **Copy changed:** the AI permission's "Photos of clothes you add, or check before you buy", Settings' AI footer,
  the privacy page and APP_PRIVACY, the camera purpose string.
- **Verified:** `make lint test`, `make verify-release`; in the Simulator with `-FitMeScreenshots` (canned
  readings: burgundy chinos, white sneakers, a bag, an unreadable answer): the menu item, the start screen, each
  verdict, Edit details judging again, Bought it adding to the grid, a duplicate, Fill in yourself, Check another.
  Against the real Claude through the staging proxy, twice, with shop-style test photos made from the demo
  cutouts: burgundy chinos were read as "Burgundy chinos · Bottoms" and came out "Adds a lot to your closet,
  unlocks 161 new outfits, goes with 34 of your pieces"; a photo of the closet's own white sneakers came out "You
  have one like it, like your white leather sneakers". About 20 s each in the Simulator.
- **Not verified:**
  - the camera (the Simulator has none) and anything on a phone; real cutouts (the Simulator has no subject lift,
    so its colors include the background)
  - Claude off with Open Settings, a failed save or lookup, the thin-closet and "Goes with what you have" headlines
    on screen (tests only)
  - dark mode, VoiceOver, the largest text sizes
- **Known and left:** counts are what the outfit search finds on eight typical days, so they're estimates ("Unlocks
  161 new outfits" for burgundy chinos in a full closet); a mid layer in a full closet usually makes no new
  outfits by that measure and reads "Goes with what you have".

## Stylist chat (2026-12-04)

Nadav's request: "Chatbot to build an outfit, and to consult about outfits I am wearing by sending a pic." The first
feature built by the split at the top of this file: planned here and with Codex, written by the Opus builder in two
rounds, each read line by line by the planner and reviewed by Codex. Plan, decisions and the review record:
[CHAT_PLAN.md](CHAT_PLAN.md).

- **What's built:**
  - the chat screen, opened from the bubble at the top of Today
  - one conversation, stored on the phone (`ChatMessage`)
  - its own permission sheet and a switch in Settings
  - a photo attached from the camera or the library
  - replies with outfit cards that Wear, Save and open like anywhere else
  - the engine's `Rules.compositionViolations`
  - the proxy's `chat` feature and allowance
- **The staging proxy has the chat (deployed 2026-12-04).** Nadav said "Try" when asked whether to deploy it;
  `npm run deploy:staging` in `server/claude-proxy`, version `6a4f616b-03f2-433e-ae69-ef8fdcf2ec76`. FitMe β can
  chat once it has a build from `1435df8` or later. **The production proxy is not deployed**: FitForMe would answer
  "The chat isn't switched on yet." It goes out with a release (`npm run deploy:production`), on Nadav's go-ahead.
- **Tried against the real Claude (2026-12-04):** in the Simulator, through the staging proxy, with the demo closet
  and no weather. Five requests in all (the Simulator's install has 30 a month).
  - "Something for a gallery opening tomorrow night, around my olive field jacket. Not too dressy." → three
    outfits, all around the jacket, all passed the engine's check and showed as cards; plain text; and it asked how
    cold it would be, as the prompt tells it to when the weather isn't known. Roughly 15 to 20 s, not timed.
  - "Around 6 degrees and dry. Which of the three would you pick?" → it picked the navy sweater look, said why the
    other two lose, and sent that one card. 7 s.
  - A library photo (a drawn figure: navy top, grey trousers, white sneakers) → a sound answer on the clothes that
    used the conversation so far ("more practical at 6 degrees"), a stored photo line ("Navy crewneck sweater, dark
    grey trousers, white sneakers") and one card: the closet's navy sweater and grey wool trousers, with the
    chelsea boots it recommended instead of the sneakers, under the field jacket and scarf. 8 s.
  - **That photo answer came on the second try.** The first came back in 6 s as "The stylist's answer couldn't be
    read. Try again." (`ClaudeError.invalidResponse`). Retry worked. The cause isn't known: three different checks
    throw that error (the response's shape, the reply's JSON, an empty reply with no outfit left) and the log
    doesn't say which. One in five is too often to leave.
  - After a relaunch the unanswered message showed "This message wasn't sent." with Retry, and Retry sent it.
  - The words run long. The first reply was five sentences and partly described the cards under it; each card's
    line was 25 to 30 words (three to five lines on the card) where the prompt asks for one short line. It also
    said "tonight" about an evening the user called tomorrow, and "very you".
  - **Hebrew works, left-aligned** (Nadav asked). A question in Hebrew got a Hebrew reply and three outfits whose
    lines are in Hebrew too, in 18 s; the prompt says nothing about language. The letters run right to left, but
    the bubble, the reply and the card's line all sit against the left edge, where Hebrew should sit against the
    right. Piece names, the occasion badge and the buttons stay in English, as the app is.
  - **Follow-up, built the same day** (Nadav: "Yes"): right-to-left text sits on the right, the stylist is told to
    answer in the user's language and in fewer words, and an unreadable answer says why.
    - Which side: the direction most of a text's strong characters take (`WritingDirection`), applied to the
      bubble's words, the reply and the card's line (the sparkle moves to the right with it). The screen itself
      stays left to right.
    - Tried against the real Claude with the new prompt, once: the same kind of Hebrew question got a
      two-sentence reply and card lines of 8 to 10 words, all on the right, in 12 s.
    - Why an answer couldn't be read: the chat's own decoding now throws
      `StylistChatError.unreadableAnswer` with the reason (not the schema, and where; or nothing to show, and how
      many outfits were sent), and the client logs under the `claude` category when the response's envelope, a
      non-HTTP response or the attest challenge is the cause. These lines are public in the log and hold no
      content, so they can be read on a phone in Console. No unreadable answer has happened since, so none of
      these lines has been seen for real.
    - Known and left: a mostly-English message that starts with a Hebrew word sits on the left, as it should, but
      iOS orders the words inside each line from the first letter, so a line can read "?the weekend". The text
      field aligns by the first letter too, while typing.
    - Not checked: an English conversation against the new prompt; a photo sent without words after Hebrew (the
      prompt now says that text is FitMe's); Arabic on screen; VoiceOver and the largest text sizes with Hebrew.
  - **Nadav's first try on his phone (2026-12-04), from his recording,** on the build before the shorter prompt.
    He sent a photo of his girlfriend ("What do you think of my girlfriends fit"). Three things, fixed the same day:
    - **The keyboard couldn't be put down** and sat over the message field and the end of the conversation. In
      the Simulator a slow drag from the conversation into the keyboard left it stuck half-way. Cause, confirmed
      by the builder: the dismissal followed the finger, the room for the conversation changed on every frame,
      and each change scrolled to the end under the finger. Now a drag or a tap on the conversation puts the
      keyboard down at once, sending does too, room given back by the keyboard moves nothing, and a new answer
      opens at its first line instead of its last (`ChatScroll` decides, one decision per update).
    - **It assumed there was nothing under her jacket** and advised covering her waist against the cold. The
      prompt now says to judge only what the photo shows and to ask when advice depends on what it doesn't.
    - **It offered him outfits he didn't ask for.** An opinion on what someone is wearing is now words only;
      outfits come when the user asks what to wear, for an outfit or for other outfits. The prompt also says the
      photo may be of someone else.
    - Tried once against the real Claude after the change: a photo with "What do you think of my friend's fit?"
      got three sentences and no cards, in 8 s, and the keyboard went down on Send.
    - **Not seen fixed where it happened:** on his phone the field ended up behind a fully raised keyboard, which
      the Simulator never showed in that exact form. The cause found explains it, but only his phone can confirm.
    - Left as they are: tapping the field always brings the end into view, even right after an answer arrived;
      if storing a message fails, the keyboard has already gone down.
    - Found by the builder and not fixed: tapping **Wear this** on a card that isn't the last makes the
      conversation shift, because the card grows and the scroll view keeps its end in place
      (`.defaultScrollAnchor(.bottom)`). Limiting the anchor to the opening position needs iOS 18.
    - The last four review fixes were checked by the builder on screen and by tests, not sent back to Codex.
  - A scripted slip, not the app's as far as is known: Send tapped while the Simulator was still typing sent the
    first 35 characters and left the whole sentence in the field.
- **Verified:** `make lint test` and `make verify-release` pass (322 engine, 75 proxy, 372 app tests). In the
  Simulator:
  - the entry on Today; "Claude is off" with Open Settings; the Settings switch; the permission sheet
  - a message stored and shown as not sent after a relaunch
  - the live staging proxy's "Unknown feature" turned into the chat's own words
  - a library photo attached and sent; the keyboard; New chat
  - in demo mode (`-FitMeScreenshots`, canned stylist): a reply with two outfit cards, scrolling both ways after it
- **Reviews:** round 1, 12 findings fixed; round 2, 18 fixed, then a scrolling bug found in the Simulator and fixed
  (the conversation broke when a reply arrived: a lazy stack, three competing scroll triggers, and the tab bar
  hiding after layout); a final Codex pass, 5 fixed (a cleared conversation's message could still upload; a slow
  photo couldn't be cancelled). Six Codex points declined, with reasons, in the plan. The last five fixes were
  checked by tests and the planner's read, not on screen, and not sent back to Codex.
- **Not verified:**
  - **Most of what the real model does**: five requests on a demo closet say little about how good the outfits
    are on a real closet, whether it keeps to the photo rules with a real person in the picture, or what a month of
    use costs.
  - Why one answer in five couldn't be read (above).
  - The camera (the Simulator has none), a real photo of a person, anything on a phone.
  - "The stylist is thinking…" and a failure line while scrolling (the canned stylist answers at once).
  - Leaving the chat while a reply is on its way and coming back (one model for the session now; not tried on
    screen).
  - "Cancel photo" while a photo is prepared, and the failure line on the off screens: not seen on screen.
  - Dark mode, VoiceOver and the largest text sizes in the chat.
  - iOS 17: the scroll trigger uses `onGeometryChange`; only the Simulator's iOS was run.
- **Known and left:** the proxy's limits listed in the plan. (The keyboard closing used to bring the view back to
  the end; fixed with the keyboard, above.)

## Review of Opus's features, and the fixes (2026-12-07)

Nadav: "I added a few more features using Opus. Please review them thoroughly with the help of Codex." Fable read
1787f78..4117121 (check before you buy, the mid-trip bag, studio photos, the judge, the ingestion runner) and ran
five Codex (sol) reviews beside its own. Three things needed him; about 25 other Codex findings were checked and set
aside as contrived or already decided. He said "Yes lets go" to the fixes and "Lower cap" for staging. Planned with
Codex, built by the Opus builder, read line by line here, reviewed again by Codex, tried in the Simulator.

- **A crop is checked for a face before it's sent.** A worn piece goes up as a crop of the photo. The crop now
  becomes a studio source only when Vision's face detector (on the CPU) answered for that exact crop and found no
  face (`ImagePipeline+Faces.swift`); `StudioPhotoMaker` checks a stored crop again before any send and drops the
  source when it fails (`dropStudioSource`, state `.notEligible`). The runner checks a saved crop before `--redraw`
  and `--rejudge` resend it.
  - **It's a veto, not a guarantee.** On Nadav's street photo (strangers behind him) Vision found no face in the
    whole photo and one in a corner crop of it. The jeans' own crop holds no faces: theirs are above the waist.
  - A body without a face is still sent. The privacy page and APP_PRIVACY say what a crop can show.
- **A bare day mid-trip has a button.** Take the only shoes out during a trip and each unworn day that wore them
  reads "Nothing planned for this." with **Choose an outfit**, which opens the existing picker. Choosing an outfit
  that wears a piece under "New in your bag" takes it off that list. Nothing replans (DECISIONS 2026-12-04 stands).
- **Saves that fail say so.** A swap, a bag change or an Undo that can't be saved leaves the trip as it was, with
  "Couldn't save that" or "Couldn't undo that". The toast's Undo closes the toast first, so the undo's own message
  isn't cleared with it.
- **Check before you buy:** a lone top or bottom is told what's missing even when the closet has a dress; watches
  and jewelry are compared by metal. A 401 from the proxy no longer sends the owner to a key field Settings doesn't
  have: "Claude isn't available right now. You can still fill in the details yourself."
- **Settings:** turning on "Use Claude" or Studio photos, whichever was off, makes the studio photos waiting in the
  inbox.
- **Smaller:** an unreadable phone palette is logged and left unset instead of comparing against nothing; the runner
  refuses `--out` inside any git checkout (Nadav's photos never land in the public repo); a thrown call to Google is
  logged; a failed judge call counts 3,500 tokens toward the daily cap.
- **Staging's daily image cap is 50** (was 200) in `wrangler.toml`. Staging takes an install ID from anyone, so the
  cap bounds the spend at about $2 a day; the runner's 18-photo set still fits twice.
- **Both proxies deployed (2026-12-07, from `de46777`)**, after Nadav signed wrangler in again (its Cloudflare
  sign-in had run out on 2026-12-05; when it says "Not logged in", he runs `npx wrangler login`):
  - Staging: version `dbe5db4d-f046-41fb-8dcf-60f2eb8c1bb5`, with the cap of 50.
  - Production, on his word ("Lets deploy production"): version `72d7f544-fe38-4069-ab2d-7fce543c5671`. It now has
    Claude's check of each studio photo and this round's server fixes; its settings didn't change (attested iPhones
    only, 500 images a day). Only the studio path changed since `fe5b42db`.
  - Checked on both: a challenge is served (200) and a malformed studio body is refused (400). On production the
    judge-only call answers 404, as it should.
  - **Not verified:** a real studio photo through production. It takes only attested iPhones; the first one from
    the next App Store build is the check.
- **Tried in the Simulator (iPhone 18 Pro, demo closet, a 4-day trip started today):** boots out, all four days
  bare with the button; the picker's empty text; boots back, offered under "New in your bag"; an outfit chosen, the
  day dressed and the list cleared; Undo on a take-out toast.
- **Checks:** `make lint test` (engine 366, proxy 166, app suites green, the runner builds) and
  `make verify-release`, run here on the final code. Codex's second review (of the fixes) found four things: two
  fixed (the runner's saved crops, a failed bag save before the trip), two left and listed below.
- **CI moved to Xcode 27** the same evening, after Nadav sent Apple's "SDK version issue" email for build 131
  ("I keep getting these"): both Mac jobs run on `xcode-27` instead of `macos-26`, with Xcode 27.2.0 (27B52) on an
  iPhone 18 simulator. Three runs on it so far:
  - Started by hand, since GitHub was slow to make a run for the push (47901130449): lint, tests, the Release
    demo-data check and the runner build passed. A hand-started run doesn't upload.
  - The push's own run, 20 minutes late (47902958167): **failed in the app tests.** The test process ended in the
    middle of `ImagePipelineTests.theStudioSourceIsThePieceOnABackgroundItCanBeCutOutOf()`, with no pass or fail
    line for it; xcodebuild started a second test process, which passed everything else. The simulator was slow
    in that run (testing took 21 minutes against 10, and it timed out connecting to the simulator early on). The
    log, through xcbeautify, doesn't say why the process ended. The test passed 30 of 30 on this Mac's simulator
    (`-test-iterations 30`) and in the other two CI runs.
  - The next push (47905378861): passed, and **uploaded Staging build 135**, the first build from Xcode 27.
  Build 132 went up from the old runner, so one more email for 132 is expected.
- **CI:** the two docs pushes before this one failed with "the job was not acquired by Runner" (GitHub had no macOS
  runner free), not on the code.
- **Not verified:**
  - That Apple's ITMS-90725 email stops with build 135 and later: only Nadav's inbox shows it.
  - Why the test process ended in CI run 47902958167 (above). If it happens again, CI should keep the test
    result bundle or the unformatted log, so the reason can be read.
  - The runner's refusal of a saved crop with a face has never run (no runner tests; it needs a saved run folder).
  - The face check on a real iPhone, and on more of Nadav's worn photos. A tiny or turned-away face can pass.
  - A save that fails, on screen (tests cover it). The Settings switches starting the waiting photos, on screen.
  - The close-up people check still answers "unknown" in the Simulator, so close-ups are never kept there.
- **Known, left:**
  - A piece whose crop was refused for a face just keeps the owner's photo, with no line saying why.
  - `ClaudeError.userMessage` still says "Claude rejected the API key. Check it in Settings." for a proxy 401 in
    capture and the stylist (the store check has the new words).
  - A day colder than anything in the closet dresses, left bare mid-trip, gets no too-cold fallback from the
    chooser. Needs the only shoes taken out and others added on such a trip.
  - `refreshOffers` runs on the main actor, like every other mid-trip action.
  - The 3,500-token estimate is also counted when Claude refuses the judge call outright (401, 429); the image cap
    bounds it.

## 0.9.4 released (2026-12-08)

- Nadav tried FitMe β build 136 on his phone and said "release". `make release VERSION=0.9.4` pushed tag `v0.9.4`;
  he approved, and **Release build 138 (0.9.4)** uploaded to FitForMe at 14:20 UTC, the first production build from
  Xcode 27. It carries everything since 0.9.3: studio photos, the stylist chat, Check before you buy, changing the
  bag during a trip, the face check on crops ([CHANGELOG.md](../CHANGELOG.md)).
- **Before tagging:** `make lint test` and `make verify-release` passed here; the production proxy already matched
  the code (nothing under `server/` changed since its deploy) and has `GOOGLE_API_KEY` set (name seen, not value).
- **CI:** the tag's first run hung in the app tests and GitHub stopped it at the 45-minute limit; no log was kept.
  `gh run rerun --failed` passed (app tests in 13 minutes). Main's run for the release commit passed its tests, and
  its Deploy job "was not acquired by Runner", so there is no FitMe β build of the release commit itself.
- That is the second unexplained app-test failure on the `xcode-27` runner in two days (a lost test process on
  2026-12-07, a hang now), each on code that passed elsewhere. If it keeps happening: per-test time limits
  (`-test-timeouts-enabled`) and keeping the unformatted log or the result bundle on failure would show which test.
- **Not verified:** 0.9.4 on a phone from TestFlight; a real studio photo through the production proxy (this build
  is the first that can make one); whether Apple's ITMS-90725 email stopped (Nadav's inbox).

## Four changes from Nadav (2026-12-08)

He asked for four things after 0.9.4: Celsius or Fahrenheit, several photos in one chat message, the same closet
in FitMe β as in FitForMe, and "How does a fleece relax fit can be under a work jacket regular fit".

- **Done: a mid layer looser than its jacket costs points in the order** (engine only; reasons in
  [DECISIONS.md](DECISIONS.md)). A fleece, hoodie or sweater cut looser than the outerwear over it loses 3 points
  (one cut) or 6 (two or more) from `ranked`, never from the match. A top is never judged: "a loose shirt can be
  under a normal fit jacket". Set aside in the too-cold fallback and when choosing the clothes for a bag; days are
  dressed from the bag with it.
  - Four rounds with the builder, each after a Codex review: a hard rule would have removed his own 5° outfit; a
    scaled score could drop the only warm outfit under the packer's cut-off; the points could put a colder outfit
    first in the fallback; and they could change a carry-on's one coat.
  - Checks here on the final code: `make lint test` (380 engine tests, 166 proxy, app tests) and
    `make verify-release` passed. With the fix switched off, the tests written for it fail (tried for rounds 3
    and 4).
  - **Not verified:** on Nadav's own closet; the size (6 points) was measured only for the first build's 3%, which
    is about the same; nothing was looked at in the Simulator (no screen changed).
- **Done: a line on any outfit that has such a stack** (Nadav asked in a side chat the same day; reasons in
  [DECISIONS.md](DECISIONS.md)). "The hoodie is cut looser than the coat over it.", plus "It's here for its
  warmth." on Today when nothing in the closet is warm enough. On Today's cards, a trip's day card and "New in
  your bag".
  - Checks here: `make lint test` (380 engine, 166 proxy, app tests with the 5 new ones) and `make verify-release`
    passed. Seen in the Simulator on a suggestion card ("Outfits with this") and on a trip's days, at the default
    and a large text size, after setting the demo fleece to Oversized.
  - **Not verified:** the warmth sentence on screen (the demo closet always has something warm enough; a test
    covers it), "New in your bag", a stylist's pick carrying the line, and VoiceOver.
  - Set aside from Codex's review: a Hebrew piece name that starts with a number is ordered wrongly inside the
    English sentence (true of every sentence that names a piece; no name is isolated anywhere yet); the warmth
    sentence also shows in "Outfits with this" (it's true there too); "Today you're wearing" has no line (it isn't
    a suggestion).
- **Done: Celsius or Fahrenheit** (reasons in [DECISIONS.md](DECISIONS.md)). "Show temperatures in" at the top of
  Settings → Temperature; until a pick, the phone's choice. `FitMe/Services/Preferences/TemperatureUnit.swift`
  holds the type, the store and the observable model every screen reads from the environment.
  - Checks here on the final code: `make lint test` (380 engine, 166 proxy, app tests) and `make verify-release`
    passed. Seen in the Simulator in °F, before the slider fix: the Settings row and its example, Today's weather
    card, summary and slider panel, a trip's day headers, and the chat opening.
  - Codex reviewed the main change; its findings on the slider's steps and on following the phone were fixed, and
    it looked at those two fixes again afterwards. The slider was then seen in the Simulator moving one °F at a
    time (64° to 66° on a short drag).
  - CI on the three commits: the first two runs failed on GitHub's side ("The job was not acquired by Runner",
    no Mac runner was free), not on the code; the third, which carries all three changes, passed and uploaded
    FitMe β build 142.
  - **Fixed after Codex's second look:** in Fahrenheit the weather card could read one degree off the line under
    it. A forecast of 18.4°C showed "feels 65°" over "Dressing for 64°" (outfits are dressed for the rounded
    18°C), and picking the card's 65° on the slider lost the day's range. The card's feels-like now shows the
    degree the outfits are dressed for. Codex didn't look at this fix again (a few lines, read here). Its other
    point, testing the real SwiftUI slider, was set aside (the project has no view tests; the slider was looked
    at in the Simulator).
  - CI on that fix (run 48150902576): lint and tests passed; the deploy job was never picked up ("The job was
    not acquired by Runner", GitHub's side), so no β build carried it by itself. The next push does.
  - Left: a forecast colder than -10°C or hotter than 40°C is dressed for at that limit, but the card shows the
    real number, in both scales (the builder noticed; it was so before).
  - **Not verified:** the default following the phone's own temperature setting (only regions are tested, with
    injected locales), and that iOS keeps the app running when that setting changes; VoiceOver on the °C/°F
    control and the slider's value; a real Claude answer in Fahrenheit (stylist, bag check, chat); the gap card,
    trip wizard and bag check screens in °F on screen (their strings are tested).
- **Done: up to four photos in one chat message** (reasons in [DECISIONS.md](DECISIONS.md)). Pick several from
  the library at once, in the order tapped; each has its own remove button in the composer; a sent message shows
  two or more as a grid, and a tap opens them full screen with swiping. `ChatMessage.photo` is unchanged and
  `morePhotosData` holds the rest; `ChatModel.attachments` keeps a place per pick. Claude gets each photo after a
  "Photo N:" line.
  - **Both proxies are deployed** with the new limit, four images in a chat request (2026-12-08: staging by the
    session, production on Nadav's "Deploy prod"). 0.9.4, which sends one photo, works as before.
  - Two rounds with the builder. Mine and Codex's review found: the photos weren't numbered in the request; one
    failed pick lost its own error (offline read as "couldn't use that photo"); the intro's photo button stayed
    live with four attached and dropped the pick; every Send read the photos of every old message; two tests
    leaned on task order or on a photo stored inline. All fixed.
  - Checks here on the final code: `make lint test` (380 engine tests, 173 proxy, app tests) and
    `make verify-release` passed. The largest request the chat can send with four photos measures 3,918,804
    bytes against the proxy's 4,500,000. Seen in the Simulator's demo mode: the picker ("Select up to 4 photos",
    numbered picks), three and four thumbnails in pick order, a sent grid of three and of four, the full-screen
    view and swiping (the builder), the consent card's new wording.
  - **Not verified:** a real message with several photos through the staging proxy to Claude (the Simulator
    install hasn't allowed the chat, and that consent is Nadav's to give): the first four-photo message on
    FitMe β is the check, both that the proxy takes it and that the answer speaks of "photo 2" sensibly. Also not
    seen: a photo slow to arrive from iCloud (the spinner, calling it off), a failed pick's message, the camera
    path, the "can't be sent together" message, VoiceOver, and whether adding thumbnails moves the list while
    reading older messages. `message.photos` unpacks up to about 2 MB each time a several-photo message is drawn;
    not profiled.
- **Done: the closet as a file** (reasons in [DECISIONS.md](DECISIONS.md)). "Export closet" in Settings makes
  one `.fitmecloset` file with the whole store and its photos and opens the share sheet. FitMe β always shows it;
  FitForMe only on a TestFlight install (`AppDistributor.current`, iOS 17.4 and later). "Import a closet file" in
  FitMe β's demo section checks a file, asks, and replaces β's closet at the next cold launch. Code:
  `FitMe/Services/ClosetFile/`, `FitMe/Features/Settings/ClosetExport*`, `FitMe/DemoData/ClosetImport*`, and
  `AppEnvironment.makeContainer()`.
  - **0.9.5 carries it** (below), so Nadav can export his real closet once he has that build from TestFlight.
    The new paragraph in [APP_STORE_LISTING.md](store/APP_STORE_LISTING.md) ("App Review notes") goes into App
    Store Connect before 0.9.5 is sent for review: reviewers must be told of a row that App Store installs
    don't show (guideline 2.3.1). He was given the text on 2026-12-08; whether he pasted it isn't known here.
  - Two rounds with the builder. Mine and Codex's review found, and the builder fixed: a confirmed import whose
    files had gone would have opened an empty closet and deleted the old one; the same for an imported closet in
    use; a kill between the two records could throw away the closet in use; an unreadable record deleted every
    import; the size check added before comparing; no cap on the number of entries; a test helper that cleaned
    up before it looked; the staging-or-production choice had no test.
  - Checks here on the final code: `make lint test` (380 engine tests, 173 proxy, app tests) and
    `make verify-release` passed ("no demo data, no closet import"). MarketplaceKit is weak-linked in the Release
    binary (`otool`), so iOS 17.0 to 17.3 still launches.
  - Seen in the Simulator (staging build, a normal launch, the demo closet): Export closet → the share sheet
    with a 15.5 MB file → Save to Files; closing Save to Files without saving goes back to the share sheet, and
    after saving the sheet closes and the app's temporary copy is gone. Then Clear closet → Import a closet
    file → the question; a tap outside it drops the unpacked copy; a yes shows "Close FitMe β and open it again
    to finish."; after reopening, the closet and its photos are back, the import before it is deleted and the
    record points at the new one.
  - **Not verified:**
    - The row in FitForMe on a real TestFlight install, and its absence on an App Store install: the Simulator
      never answers where the app came from. Tests cover the logic with the answer injected.
    - Nadav's real closet: hundreds of photos, the time the export and the check take, peak memory, AirDrop.
    - On screen: the progress bar (the demo closet exports too fast to see it), each failure message, the two
      notes under the import row, "Cancel import", VoiceOver and large text.
    - Screenshot mode after an import (it opens the default store by code; not run), and a file from a build
      with a newer store (only a store made unreadable on purpose was tried).
  - **Worth knowing:**
    - The file holds everything in the store: pieces and photos, saved outfits, trips, what was worn and the
      photos of him, Your style, and the stylist chat with its photos. It doesn't hold Celsius or Fahrenheit,
      onboarding or the AI permissions. Inbox drafts are dropped at import.
    - FitMe β's old closet is deleted in the launch that first opens the imported one. There's no way back
      other than importing another file.
    - Anyone on FitForMe's TestFlight (external testers were approved 2026-11-21) sees "Export closet" too. It
      exports their own closet only.
    - "Made by a newer FitMe" is decided from the version numbers in the file, and only when the store won't
      open.
    - An export killed half-way leaves its file in the temporary folder until the next export.
  - Set aside from Codex's review: checking the store's photo references against the unpacked files; a size
    limit on the picked file before it's copied; clearing leftovers at launch; taking the snapshot and the
    launch cleanup off the main actor. Reasons are in DECISIONS.
  - Codex looked at the fixes again (`codex-review-d2.log`): seven more points, none changed in code. Each needs
    the disk to fail between two launches of FitMe β (a record that can't be deleted, a store cut to zero
    bytes, a note that can't be written) or is about how tightly two tests pin a limit. They're listed in
    DECISIONS under "Also left".
  - The builder's and Codex's logs, the brief (`brief-d.md`) and the screenshots are in `four-changes/` in the
    session's scratchpad, which a reboot can clear.

## 0.9.5 released (2026-12-08)

- Asked whether to release or try FitMe β first, Nadav said "deploy it,". `make release VERSION=0.9.5` pushed tag
  `v0.9.5`; its checks passed first time, he approved, and the deploy job finished at 22:44 UTC. That is
  **Release build 146 (0.9.5)** for FitForMe, going by the run number, which CI uses as the build number (the
  upload line in the log wasn't read: `gh run view` kept hanging).
- It carries the five changes above: the looser-layer points and line, Celsius or Fahrenheit, up to four photos
  in a chat message, and "Export closet" on TestFlight installs ([CHANGELOG.md](../CHANGELOG.md)).
- **Before tagging:** `make lint test` and `make verify-release` had passed here on the same code (the commit
  before the version bump). The production proxy already takes four chat photos. The FitMe β build of the
  closet-file commit hadn't finished when the tag was pushed, so that commit hadn't been on β; it passed 11
  minutes later.
- **FitMe β:** build 145 is the closet-file commit, the first β build with the Fahrenheit card fix; build 147 is
  the release commit.
- **Not verified:** 0.9.5 on a phone from TestFlight; "Export closet" showing there and the file importing
  into FitMe β (the first real use is the check); a chat message with several photos through the production
  proxy; whether the review-notes paragraph is in App Store Connect.

## The store page brought up to date (2026-12-09)

Nadav asked "I think we are ready to deploy to the app store right?". The build was; the store page wasn't: the
listing, review notes and screenshots were from mid-November. He said "Yes, update them".

- **Listing** ([store/APP_STORE_LISTING.md](store/APP_STORE_LISTING.md)): the description now has studio photos,
  the stylist chat, Check before you buy and accessories, and names both AI companies (Anthropic, and Google for
  studio photos). The review notes walk a reviewer through all three permission screens ("Before you start",
  "Studio photos", "Before you chat") and say the chat is one person and an AI, with nothing published. Name,
  subtitle, promotional text, keywords and URLs are unchanged. `scripts/check-listing.py` passes.
- **Age rating:** the old note said "FitMe has no chat". The new one says how to answer for an AI chat, with
  Apple's two pages linked. It is our reading: Apple's pages have no question on AI chat as such.
- **Screenshots:** both sets regenerated with `make screenshots` from today's code. The first one now shows Today
  from the top (weather, occasions, the chat button, one whole outfit): the old slow swipe landed halfway through
  an outfit since Today grew. All five looked at in the 6.3-inch set, four in the 6.9-inch set; `4-closet` came
  out byte for byte the same.
- **Not verified:** anything inside App Store Connect. Whether the listing, screenshots, App Privacy answers
  and age rating were ever entered there isn't known here; the App Privacy answers must now cover Google and chat
  photos ([APP_PRIVACY.md](APP_PRIVACY.md)). The live questionnaire's wording for AI chat wasn't seen.
- **Open, Nadav's to decide:**
  - ~~Which version goes to review~~ Decided: asked whether to cut 1.0.0 or submit 0.9.5, Nadav said "Submit
    0.9.5". So **0.9.5 (build 146) is the first version to go to App Review**, and he submits it himself in App
    Store Connect. The version record there must be numbered 0.9.5 for build 146 to be selectable. Not known
    here: whether he has submitted, or what the review said.
    **Changed the same day:** he then said "Support women first" (next section). Women's closets are on `main`
    and not in build 146, so the version to submit is the next release, which he hasn't asked for yet.
  - The external beta (launch plan M5: 10 to 20 people for two weeks, to measure cost per user) never ran, so
    the per-device allowance and the daily spending cap are still guesses.
  - 0.9.5 hasn't been tried on a phone.

## Women's closets (2026-12-09)

Nadav asked "will the app work for women also?" (it was tuned for menswear), then said "Support women first".
Design and reasons: the top entry of [DECISIONS.md](DECISIONS.md).

- **What's built:**
  - **The question:** "Clothes: Men's / Women's / Both", first in `StylePreferencesEditor`, so it is on the first
    run's style step and in Settings → Your style. A first run can't continue without it; an existing user sees
    it unset and is never asked. Stored as `StylePreferences.wardrobe`; nil behaves as men's.
  - **Engine:** formal needs a jacket only for men's; a skirt is fine at work and isn't "one like" a pair of
    trousers; Insights and Check before you buy use the staples for the choice (`GapCatalog.staples(for:)`, ten
    new women's staples).
  - **App:** the stylist, the chat and tagging prompts, Find online's department, Your style's line in Settings,
    "A dress and shoes are enough too." where a first outfit is described, and a trip's "Repeats a dress".
- **Rewritten 2026-12-11.** Nadav watched the first cut and said a stranger "would not know what this app
  does". The story is now: "The app that picks outfits from your own clothes." on the first frame over a drawn
  phone, then "1. Photograph your clothes." and "2. Get an outfit every day.", then the end card. Opening B is
  "Nothing to wear? This app dresses you from your closet." The swap beat is out. Codex read the old and new
  scripts cold as three strangers; the new one was understood in the first four seconds, the old one was not.
  He asked whether a skill could help: the catalog's video-ad plugins (OpenClips, Creative Claw) were shown to
  him; they are third-party generators and were not used.
- **The sound's ending (2026-12-11).** He watched the rewrite: "Its better", and "something is tweeking in the
  sound at the end". The samples showed no click or clipping. What was unusual there: seven paper sounds in
  1.3 seconds, off the drums' grid (two of them one frame apart), a held chord from one bar rubbing against the
  next, and a 41 Hz tone. I changed `audio.js` myself (a few lines): the groove now stops on the logo's hit, one
  chord rings out to the fade, the words arrive silently and the four pieces get a soft paper sound each.
  I cannot hear it; he listened to the new files and said the glitch is "Gone".
- **How the first cut was made:** planned with Codex (it found that both places that drop stated taste would have dropped
  the choice too), built by the Opus builder, reviewed line by line here and by Codex. Eight findings went back,
  one a real bug Codex found: on a hot formal day blazers filled the search for a women's closet before being
  rejected, which could leave no outfit. All fixed, the two behavior fixes test-first.
- **Run here after the fixes:** `make lint test` (engine 407 tests, proxy 173, app tests) and
  `make verify-release`, all passing.
- **Seen in the Simulator (iPhone 18 Pro Max, a fresh install):** the first run's style step with nothing
  chosen, its note "Choose Men's, Women's or Both to continue." and a Continue that does nothing until a choice;
  the dress sentence on "Add your first clothes" and on Today's empty card; "women's clothes" under Your style in
  Settings; Insights on the demo closet with Women's chosen (black midi skirt, black ballet flats, navy wrap
  dress first) and a staple's outfits page without the line about the picture.
- **Not verified:**
  - **No real woman's closet has been through it.** The engine was judged on a 27-piece test closet written
    here (`WomensCloset.swift`): every occasion got outfits in cold, mild, hot and rainy weather.
  - **Claude tagging real photos of dresses, skirts, flats and heels** with the new prompt wasn't run. The
    engine bars warmth-1 shoes under 20° and in rain, so flats and pumps tagged 1 instead of 2 would vanish
    from most days: the first thing to look at if a woman's closet gets few outfits.
  - The stylist and the chat with the womenswear prompts: not called.
  - Not seen on screen: the picker as a menu at accessibility text sizes, Find online's search for a women's
    closet (unit-tested), the trip badge "Repeats a dress", Insights refreshing after the choice changes in
    Settings, Check before you buy.
- **Known rough edges, left on purpose:**
  - No tights: a dress is offered bare-legged at 5°.
  - The women's staples had no photo in 0.9.6 (a skirt showed the trousers glyph on a color tile). They have
    one since 2026-12-09: see "Women's staple photos" below.
  - Work's dress code lets a tank top with strappy sandals through at 25° (the same loose rule men's closets
    get).
  - The demo closet and the store screenshots are menswear.
  - "Repeats a dress" is also said for a jumpsuit, and when a jacket is what repeats.
- **The store page** ([store/APP_STORE_LISTING.md](store/APP_STORE_LISTING.md)) now says men's and women's, has
  `womenswear` in the keywords (100 of 100 characters) and walks the reviewer through the new question. It is
  for the next release, not 0.9.5.
- **Answered (2026-12-09):** Nadav said "Yes, make them" to image credits for the women's staple photos.

## Women's clothes on real photos, and 0.9.6 (2026-12-09)

- **0.9.6 cut.** Asked whether to release with women's closets, Nadav said "Release 0.9.6".
  `make release VERSION=0.9.6` pushed tag `v0.9.6`. Run 153's checks passed (lint, engine, app, proxy), Nadav
  approved the deploy, and it finished at 09:44 UTC: Release build 153 (0.9.6) is uploaded to TestFlight for
  FitForMe, going by the run number. No proxy change since 0.9.5, so nothing to deploy there.
  - The tag was pushed before the `main` run of the women's commit had finished; that run (151) passed later.
  - **0.9.6 is now the version to submit**, with the listing as it stands in
    [store/APP_STORE_LISTING.md](store/APP_STORE_LISTING.md). The version record in App Store Connect must be
    numbered 0.9.6.
- **A flaky test in CI:** run 150 (a docs-only commit) failed on
  `ChatPhotoTests.aCameraShotIsSentUprightSmallAndUnderTheCap`; runs 149 and 151 passed it, and it passes here.
  The log shows the suite passing in one test process and the failure listed at the end, with no expectation
  printed. Not looked into further. If a release run fails on it, rerun with `gh run rerun <id> --failed`.
- **Real photos.** Nadav: "generate real womens clothes and verify on them that everything works". Twenty
  generated everyday photos (beds, hangers, floors, a mirror selfie in a cocktail dress; about 15 image credits)
  went through `make ingestion-run ARGS="--live"` on the staging proxy, with the new tagging prompt. Photos and
  output are in the session scratchpad only.
  - **Tagging:** 19 of 20 on the first try; the ballet flats got `status 500` after 10 s and were tagged on a
    second run. Kinds, subcategories ("midi skirt", "wrap dress", "sheath dress", "pumps", "ballet flats") and
    the warmth and formality of the women's pieces came out as the prompt asks: pumps and flats warmth 2, sandals,
    mini skirt and sundress 1, sheath dress and silk blouse formality 4. Two names were off (a black blazer
    "Navy", a black tank "Navy ribbed camisole"); colors are measured from pixels.
  - **Studio photos:** 14 of 20 accepted (the worn dress came out as the dress alone); 5 `tooClose` (the piece
    reaches the frame edge) and the sneakers `judgedDifferent`. The same as for any closet.
  - **Engine, on those tags with Women's chosen** (a scratch script on `FitEngine`, not in the repo): outfits for
    all 20 of casual, smart casual, work, date and formal at 5°, 15°, 25° and in rain; formal at 25° is the dress
    with pumps, or the blouse with trousers and pumps, no jacket; a five-day trip with a formal dinner and a rainy
    day packed 15 of 20 and left nothing undressed; the shop check called a second black midi skirt "one like it"
    and didn't take the black trousers for it.
  - **Seen and left:** a camisole with the midi skirt ranks first for work at 25°, and a wrap dress with white
    sneakers is offered for work; a dress is offered bare-legged at 5°; "Best next buy" was a white oxford shirt,
    brown loafers and dark jeans (the staples shared with men's closets).
  - **In the app** (Nadav: "Yes, turn it on", for Allow AI in the Simulator's test app). A fresh Debug install
    on the iPhone 18 Pro Max Simulator, Women's chosen, all 20 photos picked from the library at once:
    - All 20 were tagged and added; the review page for the pumps reads Shoes, pumps, Dressy, Light.
    - Find it online searched for "Nude patent leather pumps women's".
    - Today at 20°, casual: the sundress with the cardigan, sneakers and tote first. Formal: the black dress
      with the pumps, no jacket; the worn photo shows cropped below the face.
    - Get stylist picks answered live, with a sentence per outfit (the breton top with the jeans and sneakers).
    - Insights: 20 pieces, 94 looks (the scratch script's number). Best next buy was a white oxford shirt, dark
      indigo jeans and brown suede chelsea boots, each with **the men's product photo**: this closet already
      has the women's staples, so the shared ones are what's left.
    - The pieces show as the whole photo, background included, since the Simulator has no subject-lift model
      and studio photos were left off: that sheet is a second consent (Google), and he had been asked about
      Claude only, so it got "Not now".
    - A sweater with the mini skirt and sandals was the fifth casual pick at 20° ("Good match").
  - **Still not verified:** studio photos inside the app (in the runner only), the stylist chat (its own
    consent), a trip packed on screen with the "Repeats a dress" note, Check before you buy on screen.
  - **Worth doing next:** keep this tagged closet as an engine fixture (the tags are in the scratchpad's
    `women/items.json`), so the real-tag case is tested and not only the hand-written one.

## Women's staple photos (2026-12-09)

- **What Nadav asked:** told that Best next buy on a women's closet showed the men's product photos, and that
  the ten women's staples had none, he said "Yes, make them" (about 12 image credits).
- **Released in 1.0.0** (see "1.0.0 cut" below). 0.9.6 (build 153) doesn't have it.
- **What's in:**
  - Fifteen new photos in `FitMe/Resources/Staples/` (35 in all, 6.1 MB): one for each of the ten women's
    staples, and a women's cut of five shared ones, named `<item id>-women.png` (white oxford shirt, dark
    indigo jeans, brown suede chelsea boots, navy blazer, camel overcoat).
  - `StaplePhotos.cutout(for:wardrobe:)`: a women's closet gets the `-women` photo when there is one; men's
    and both keep the plain one. `GapCard` and `GapExamplesView` take the wardrobe from `InsightsView`.
  - Check before you buy is unchanged: it pictures the piece from the shop photo, not from a staple.
- **How the photos were made** (no script in the repo):
  - Generated as catalog photos on white, 1024 px square (gpt_image_2_6, 0.75 credits each: 11.25 credits,
    balance 174.4 after).
  - Cut out on the Mac with Apple's subject lift (`VNGenerateForegroundInstanceMaskRequest`, a scratch Swift
    file), then cropped to the piece, scaled to 452 px on the long side and centred on a clear 512 px square,
    which is how the first twenty are framed.
- **Checked:**
  - `make lint test` and `make verify-release` pass (run by the builder and again by me). The built Release
    app holds 35 `gap-*.png`, 5 of them `-women.png`.
  - My review of the diff and Codex's (sol): no findings.
  - In the Simulator, on the generated women's closet: Best next buy shows the women's shirt, jeans and boots,
    and the shirt's outfits page uses the women's shirt in the header and in each outfit.
- **Not verified:**
  - The ten women's-only photos on screen: that closet already owns those pieces, so Insights doesn't suggest
    them there. A test checks each one decodes for each wardrobe; I looked at all fifteen on a contact sheet.
  - A men's closet on screen after the change (tests pin that it gets the same files as before).
- **Left as they are:** the other shared staples keep one photo for everyone (white sneakers, brown loafers,
  running shoes and shorts, white tee, the two sweaters, training tee, denim jacket, rain jacket). The loafers
  are the most clearly a men's shoe. A closet set to Both sees the plain photos.

## 1.0.0 cut (2026-12-09)

- **What Nadav asked:** asked whether to cut 0.9.7 or submit 0.9.6, he said "I want the app store release to be
  1.0.0".
- **Done:** `make release VERSION=1.0.0` (commit "Release 1.0.0", tag `v1.0.0`, pipeline run 159). 1.0.0 is
  0.9.6 plus the women's staple photos; no other code changed.
- **Checked before the tag:** `make lint test` and `make verify-release` on the same code (only docs and the
  changelog changed after). CI on `main` hadn't run on the staple-photos commit: run 157 was cancelled by the
  next push, as queued runs are. The tag's own run does the full checks.
- **Waiting on Nadav:**
  - The EU: declare trader status in App Store Connect (see "Live" below). Until then the app isn't in any
    EU country's store.
- **Run 159:** lint, tests and the proxy's tests passed. Nadav approved the deploy; it finished at 11:28 UTC
  (build 159 uploaded to TestFlight for FitForMe). CI on `main` is green too (runs 160 and 161).
- **Submitted for review (2026-12-09).** Nadav edited App Store Connect himself, was stopped by "an Admin must
  provide information about the app's privacy practices", filled in App Privacy from
  [APP_PRIVACY.md](APP_PRIVACY.md) (four data types, App Functionality, not linked, no tracking), and submitted:
  "1 Item Submitted", review within 48 hours, the answer comes to him by email. App Store Connect shows the
  version as 1.0.
- **Approved (2026-12-09), not on sale yet.** His screenshot of App Store Connect, the same day: "iOS App
  Version 1.0", "Ready for Distribution". Above it: "This app was removed from sale from the App Store. Go to
  Pricing and Availability to add it back to the App Store." So Apple passed the review, and the app has no
  country it is sold in. He sets that himself: Pricing and Availability, App Availability, pick the countries,
  save. The price should read Free.
- **China mainland:** the same page shows two notices, "Security Assessment Required for China Mainland
  Distribution" (existing apps by Jan 31, 2027, new apps at once) and "AIGC Services Declaration Required for
  China Mainland Distribution". Advice given: leave China mainland out of the countries; the notices then don't
  apply. His decision, not recorded yet.
- **Live on the App Store (2026-12-10).** He set the availability and sent the link:
  <https://apps.apple.com/app/id6831442093>. Checked from here with Apple's public lookup
  (`https://itunes.apple.com/lookup?id=6831442093&country=xx`) and by loading the page: FitForMe, version 1.0,
  Free, Lifestyle, 17+, iOS 17.0 or later, five iPhone screenshots, the description from the listing file.
  - **Listed:** us, ca, gb, il, au, jp, br, in, ch, no.
  - **Not listed:** cn (as advised), and every EU country tried: de, fr, es, it, nl, ie, se, pl.
  - **Why the EU is missing, most likely:** trader status under the EU's Digital Services Act isn't declared.
    Apple keeps an app out of the EU stores until it is ([OWNER_CHECKLIST.md](OWNER_CHECKLIST.md), step 5). Not
    confirmed: App Store Connect can't be seen from here, and he may have left the EU out on purpose.
- **Not verified:** a download from the store and the app's first run from it; searching the store by name;
  1.0.0 on a real phone; the listing and screenshots as the page shows them on a phone.

## After 1.0: an example, the studio photo explained, one AI row (2026-12-10)

- **What Nadav asked,** after his own first run of the App Store app: "Show an example of how to add clothes on
  onboarding", "Check if the studio photo works if i add to closet before it finishes loading. Also explain the
  studio photo better", and "No need for all the AI knobs in the settings. A regular user wont understand it and
  will get overwhelmed". On the AI switches he chose: "One row, rest inside, everything is on by default (remove
  from onboarding, just show the explanation and say that you can turn it off in the settings)", and, told that a
  lone Continue could get an update rejected, "Continue + small opt-out". The decision is in
  [DECISIONS.md](DECISIONS.md).
- **The studio photo check:** a piece added before its studio photo is ready still gets it. It did before this
  work: the photo is found by the piece, in the review screen or in the closet
  (`StudioPhotoFlowTests.aDrawingThatArrivesAfterAddToClosetLandsOnThePiece`), and it was seen in the Simulator on
  the 1.0.0 code, added about ten seconds after tagging. If the app is closed before the photo arrives, the piece
  shows "Make a studio photo". A piece added with studio photos off can get one later the same way, one at a time.
- **What changed:**
  - **One screen, "FitMe uses AI"** (`AIExplanationView`), replaces the three questions (`AIConsentView`,
    `ChatConsentView`, `StudioConsentView`). It names what goes to Claude and to Google. On a first run "Continue"
    turns on the details, studio photos and the chat; "Continue without AI" is under it, small.
  - **Someone who updated from 1.0** with Claude allowed and the chat or studio photos never asked sees the screen
    once, as a sheet: "Continue" turns on what was never asked, "Not now" leaves those off. A "no" given in 1.0
    stays a "no" either way.
  - **Settings** has one row, "AI and privacy" (On or Off). Behind it: Use AI, Stylist chat, Studio photos with the
    example pair, the privacy policy. Turning Use AI on with something never asked shows the screen first.
  - **"Add your first clothes"** shows the example (`AddClothesExample`): a photo of a jacket on a bed and, when
    studio photos would be made, the studio photo the app made of that same photo. Under it, what happens to each
    photo, and three tips. The jacket photo is generated; no photo of Nadav's is in the repo.
  - **The review screen** says under a piece whose studio photo is still being made: "You can add this piece now.
    The photo will follow it into your closet."
  - **Where a question used to open** (the chat, the review screen, a piece), there is now a line pointing at
    Settings when that part is off.
  - **Docs that go with it:** the privacy policy on the site (true for 1.0 and for this), App Privacy notes, and
    new App Review notes in [APP_STORE_LISTING.md](store/APP_STORE_LISTING.md). The site publishes on push.
- **How it was made:** plan checked with Codex, built by the builder, reviewed line by line here and by Codex
  (twice). The reviews turned up seven things, all fixed:
  - Codex: the onboarding AI step could switch off the Claude a 1.0 user had allowed (someone who closed 1.0
    mid-onboarding, then updated). That step now shows the update's version, whose "Not now" keeps Claude.
  - Codex: the screen didn't say the chat sends the conversation so far.
  - Codex, second pass: "Continue" also sends the photos already waiting in "Photos to review" for studio
    photos, and the screen didn't say so. It does now (a sentence added here, not by the builder).
  - Here: the studio tile was only filled in its middle; two intro texts weren't true in every case ("on from
    the start" shown after a Settings switch, and to someone who had turned the chat off); a comment claimed
    something nobody reported; a helper sat in the wrong file.
- **Checked:** `make lint test` (the engine's 407 tests, the app's suite, the proxy's 173) and `make verify-release`
  on the final code. In the Simulator (iPhone 18 Pro Max, Debug build of FitMe β):
  - The test app as 1.0 left it (Claude allowed, chat never asked): the update sheet came up at launch; "Not
    now" closed it, left the chat off and studio photos on.
  - Settings: the one row, the page behind it with AI on and with AI off, and Use AI turned on from off: the
    screen came up, and its "Continue without AI" closed it with nothing changed.
  - A clean install: Welcome, "FitMe uses AI", "Continue without AI", weather, style, "Add your first clothes"
    with the photo alone and the no-AI line, at the default text size and at a large accessibility size.
  - A clean install started with the two answers Nadav gave for this test app (Claude and studio photos, passed
    as launch arguments, the chat unanswered): onboarding opened on the update's version of the screen, "Not
    now" went on, and "Add your first clothes" showed the pair with the studio photo.
  - A new photo added from the library: the review screen showed "Making a studio photo… You can add this piece
    now. The photo will follow it into your closet."; added at once, and the closet showed its studio photo a
    few seconds later.
  - The test app's data was copied out and put back around the clean installs; it now has 22 pieces.
- **Not verified:**
  - "Continue" was never tapped on any version of the screen: it turns the chat on, and in the test app that
    yes is Nadav's (he gave it for Claude and for studio photos only). What it does is covered by tests
    (`AIConsentTests`), not seen.
  - Photos waiting in "Photos to review" going out on Continue: the rule is tested (`turnsOnStudio`), the
    sending wasn't seen.
  - Dark mode, a small iPhone, VoiceOver, and a build that can't make studio photos.
  - A real update from the App Store's 1.0 to this build, and any of it on a phone.
  - Left as found: the test suites leave empty `…Tests-<uuid>.plist` files in the Simulator app's Preferences
    folder. Harmless, older than this work.
- **Released as 1.0.1 (2026-12-10).** Nadav tried the staging build (CI run 166) on FitMe β and said "Worked,
  deploy 1.0.1". `make release VERSION=1.0.1` tagged `v1.0.1` on `ec0b6da`. The proxy hasn't changed since
  1.0.0, so no production proxy deploy goes with it.
  - **Checks before the tag:** `make lint test` and `make verify-release` passed here on the same code
    (`9d97ac7`), and CI run 166 passed on it. They were not run again on the release commit, which changes only
    the version number and the changelog; CI runs them on the tag.
  - **The listing text changed for 1.0.1** ([APP_STORE_LISTING.md](store/APP_STORE_LISTING.md)): "What's New in
    This Version" is new, the description's last paragraph no longer says each AI feature asks first, and the
    App Review notes are new.
  - **Nadav's to do:** approve the production deploy in GitHub Actions; then in App Store Connect add version
    1.0.1, pick the build, paste the three texts, and submit for review.

## Studio photos fail in FitForMe 1.0; the proxy now keeps a record (2026-12-10)

- **What Nadav reported:** a screenshot of "Couldn't make a studio photo. Your photo is kept." on a pair of shorts,
  then "It doesnt work for any clothing right now", in FitForMe from the App Store. He asked whether Google's
  balance had run out, for a message that says why ("make it user friendly"), and to "log it in the proxy so you
  can analyze what happened".
- **What is known:**
  - Not Google's balance: production's live log showed his request at 11:03 (Israel time) arrive, Google draw, and
    the judge answer in 4.6 s. The old log line didn't say what the judge answered.
  - Staging drew the same shorts (cropped out of his screenshot) and the judge said "same", twice. One low-quality
    crop, so it proves little.
  - Both proxies ran the same code (deployed 2026-12-08), and the studio code is identical in 1.0.0 and today's
    `main`.
- **The cause, from the record:** the phone that failed for every piece had used its 100 studio photos for the
  month. Production logged one request drawn and passed (11:16), then three refused in under 200 ms with
  `outcome: "refused"`, `status: 429`, `type: "allowance_exceeded"`. The app showed the one generic sentence for it.
  - That closet has 48 pieces and one draft (counted from a screen recording), so about two requests per piece.
    Nothing in the app sends a piece twice by itself (read: `CaptureModel`, `StudioPhotoMaker`). What counts
    without a new piece: a retry after the judge rejects a drawing (only a failure on Google's side is given
    back), a drawing the phone never received because the app was closed while it was made, and photos retaken
    or deleted. Which of these it was is **not known**; the record has no device in it, on purpose.
  - The shorts in the first screenshot: Nadav says they were tried after the limit was reached, so they were
    refused like the rest, and refused requests take nothing from the month. Not checked against the record: those
    requests came before it existed.
- **The record** ([DECISIONS.md](DECISIONS.md), 2026-12-10): one object per studio request in Workers Logs, kept 7
  days, with the outcome, the judge's codes and timings; never the photo, the name or the device's key. Built by
  the builder from a plan checked with Codex, reviewed here and by Codex (two fixes: a record when the handler
  throws, Google's status kept when dropping its reply fails).
  - **Deployed:** staging, then production with Nadav's go-ahead ("Yes deploy"), version `f1ea3e0d`.
  - **Checked:** `make lint test` (the engine's 407 tests, the app's suite, the proxy's 201) and `make verify-release`; on staging a real
    request logged `outcome: "same"` with its fields, and an invalid one `outcome: "invalid"`, read from
    `wrangler tail --format json`.
  - **Not verified:** what Workers Logs stores beside each record with the per-request log off (Cloudflare's own
    request metadata). It can only be read in the Cloudflare dashboard (Workers → the Worker → Logs), which needs
    Nadav's sign-in. If it shows an IP or the install ID, turn Workers Logs off again and say so in the policy.
  - **To read the live log:** from `server/claude-proxy`, `npx wrangler tail --env production --format json`.
- **Nadav's to do:** add the "Other Diagnostic Data" row in App Store Connect → App Privacy
  ([APP_PRIVACY.md](APP_PRIVACY.md)).
- **Nadav decided (2026-12-10):**
  - "Raise the limit to 300": `studio` is 300 in `ALLOWANCE` for staging and production, deployed to both
    (production `54465d0b`). Checked: the proxy's 201 tests, and both deploys list the variable. Not checked: a
    request from the phone that was refused. Tagging stayed 200 a month then; it met that limit on 2026-12-10 and is
    500 now.
  - "Dont stop counting failures": a drawing the check rejects still counts against the month.
  - 1.0.1 is held: "Hold and ship it together with the clearer message and a few other bug fixes (i have more)".
    He had approved the `v1.0.1` run's production deploy before deciding (run 168, deploy finished 09:32 UTC), so
    a 1.0.1 build is uploaded to App Store Connect; it isn't submitted for review. The next release is 1.0.2 (a
    published tag never moves).
  - He asked whether a drawing lost when the app is closed can be fixed, "so when a user opens his phone he gets
    his items": the app's side is done, see "A studio photo isn't lost when the app is left or closed" below.
    The server's side (hold a drawing the phone didn't confirm, 24 hours) is next.

## The note under a piece says why its studio photo failed (2026-12-10)

- **What Nadav asked:** "Yes but make it user friendly", then "Why does she not see a clear message that she is
  over the limit?".
- **What changed** ([DECISIONS.md](DECISIONS.md), 2026-12-10): `StudioFailure`, kept as text on `ItemRecord` and
  `CaptureDraft` (`studioFailure`), set by `failStudio(_:)` wherever the state becomes `.failed`, cleared when a
  piece goes pending, gets its studio photo, a new photo or loses its source, and carried in `StudioPhotos` through
  Add to closet and both Undo paths. `studioNote(canMake:)` picks one of eight sentences; a failure the app can't
  place (an unverified install, a refused request, a store from before) keeps the old sentence.
  `PrivacyInfo.xcprivacy` declares Other Diagnostic Data for the proxy's record.
- **How it was made:** planned with Codex (eight findings folded into the brief), written by the builder, reviewed
  here line by line and by Codex. Changed after review, here (words and spacing):
  - The limit, pause and unavailable notes are in the past tense. Codex: the reason is stored, so "at their limit
    for today" would still be shown the next day.
  - "Couldn't reach the studio" became "The studio wasn't available": a missing verdict or a busy proxy isn't a
    connection failure.
  - The month's note says when more come ("More come on the 1st").
  - The note is padded 12 points at the sides. In the Simulator the three-line note's first line was cut at both
    ends by the closet row's rounded corners.
- **Checked:** `make lint test` (the engine's 407 tests, the app's suite including the new ones, the proxy's 201)
  and `make verify-release`, after the review changes. In the Simulator (iPhone 18 Pro Max, the test closet, three
  pieces marked failed in its store and put back afterwards): the "couldn't tell" note on three lines and the
  month's note on two, whole, above "Make a studio photo".
- **Not verified:**
  - Only the closet screen was looked at in the Simulator (three notes, put there by editing the test store);
    the review screen's card wasn't.
  - No real refusal was driven through the app: the mapping from each error is tested, the proxy's reply isn't
    replayed end to end.
  - `ImagePipelineError` → "didn't come out clean" is tested as a mapping only.
- **Known, left alone:**
  - At the monthly limit, each new photo still uploads its source to the proxy to be refused, and the button
    still shows.
  - A photo that needed permission (`consentNeeded`) lands as failed with the old sentence, and is then skipped
    when waiting photos are sent after permission is given; `notWanted` after a failed lookup likewise.
- **It reaches the App Store** with the next release Nadav asks for; 1.0.1 (tagged) doesn't have it.

## A studio photo isn't lost when the app is left or closed (2026-12-10)

- **What Nadav asked:** "Drawing the phone never received - this sound like a problem. Can it be fixed so when a
  user opens his phone he gets his items?"
- **What was wrong:** the proxy counts a studio photo when it takes the request. Leaving the app while it was drawn
  could suspend the app mid-request, and closing it lost the reply: the photo was counted and never arrived. At the
  next launch the piece said "The studio photo wasn't finished", and trying again counted a second one.
- **What changed** ([DECISIONS.md](DECISIONS.md), 2026-12-10), app only:
  - A drawing under way asks iOS for background time (`AppActivity`, `BackgroundHold`), held until the result is on
    the piece and saved, given back exactly once.
  - Nothing is first sent while the app is in the background: `StudioPhotoMaker.draw` waits for the foreground, and
    `ProxyStudio` waits again right before each POST.
  - A piece still pending at launch is sent again, once, by itself (`lostJobs`, `resumePending`). The stored mark
    `studioResent` is set and saved right before that send; a piece found pending with the mark fails as
    "wasn't finished", to be tried by hand. A draft still processing isn't sent twice.
  - An imported closet (β) never sends by itself: its pending pieces are settled as failed when it is unpacked and
    again when it is switched to at launch.
  - The app hosting unit tests doesn't run `resumePending()` (`AppEnvironment.isHostingTests`): it opens the
    Simulator's own store with the real proxy.
- **How it was made:** planned with Codex (its findings shaped the brief: a save that can fail before any resend, a
  separate stored mark, the gate at the real POST, single entry). Written by the builder. Reviewed here line by
  line and by Codex, twice. Fixed after the first review, by the builder:
  - The mark was saved for the whole backlog up front, so with more than three lost photos the ones still queued
    when the app closed again were failed without being sent. Now each is marked as it goes.
  - A closet confirmed by the build before and switched to at launch wasn't settled.
  - A wait for the foreground that ends by cancellation went on to send. Now nothing is sent, and the piece stays
    pending for the next launch.
- **Checked:** `make lint test` (the engine's 407 tests, the app's suite, the proxy's 201) and `make verify-release`
  after the fixes. In the Simulator (iPhone 18 Pro Max, the test closet, the staging proxy):
  - "Make a studio photo" on a coat, Home pressed at once: the piece went from pending to done in the store while
    the app stayed in the background. This shows the path works, not that the background time was needed: the
    build before wasn't tried the same way.
  - The same on a pair of shoes, the app terminated three seconds in: pending in the store, no mark. Opened
    again: marked within four seconds, done within sixteen. Staging's record shows two drawings for the shoes,
    both judged "same": the first was counted and never received, which is what the server hold is for.
  - The test closet now has studio photos on those two pieces.
- **Not verified:**
  - Nothing was tried on an iPhone. Suspension and background time are iOS's; `UIKitAppActivity` has no unit
    tests, and the Simulator is more lenient than a phone.
  - Leaving the app in the middle of an import of several photos; a drawing that waits in the background and goes
    when the app comes back (tested with the fake only); a marked piece failing at the following launch (tests only).
- **Known, left alone:**
  - The second send is counted by the proxy like any other, until the server hold makes picking up a finished
    drawing free.
  - The mark is saved before the face check, the signing and the proxy's own wait. Terminated in that window, the
    piece fails with the note at the next launch though its second send never went; a tap tries again, nothing is
    counted for it. (Codex, second review.)
  - Background time that ran out while a request waited for the foreground isn't asked for again when it is sent.
    (Codex, both reviews.)
  - A send cancelled in the proxy's own wait keeps its mark, and a cancelled job stays "unfinished" for that run.
    Only the launch's task being cancelled does this.
  - A draft whose processing fails again at launch still gets one drawing from the photo it had, as before.
  - A closet an older β build switched to and quit before finishing its first launch could still hold a pending
    piece. Not handled: β only, and a window of a moment.
  - A request that fails while the app stays alive isn't retried by itself. That comes with the server hold, where
    a retry can't be drawn twice.

## The Instagram ad: a first cut is built (2026-12-10)

- **Asked:** Nadav wanted an ad for Instagram ("snappy, trendy, motion graphics"), planned with Codex, then said
  "Lets go". The plan is [AD_PLAN.md](AD_PLAN.md); the ad is code in [`marketing/ad/`](../marketing/ad/) (its
  README has the commands and where every picture and font comes from).
- **What it is:** one page whose picture depends only on the frame number, stepped in headless Chrome and encoded
  with ffmpeg. `npm run render` makes `out/fitforme-ad-a.mp4`, `out/fitforme-ad-b.mp4` (the second
  opening) and `out/fitforme-ad-6s.mp4` (for Stories), 1080x1920; `out/` is not in git. Four beats: what the app
  is, step one, step two, the end card. The app screens are real captures on the demo closet, taken in the
  Simulator in screenshot mode (`-FitMeScreenshots`).
- **How it was made:** the builder wrote it in three passes. The first cut was too small and too calm (the app
  screens under half the frame's width); my review and Codex's agreed, and the second cut fixed it. Codex's second
  review found the smaller things (headlines spliced during the wipes, opening B showing A's words for six frames,
  the logo landing behind a wipe).
- **Checked:** `npm run check` passes here: each file's size, length, codecs, a regular 30 fps, a clean decode, no
  edit list (Meta rejects them), and on all 1,080 frames every word, the logo and the point of each app beat
  inside Instagram's safe area. I looked at the contact sheets and at the frames around every landing and wipe.
- **Not verified:** Nadav has watched and heard the videos (the story "Its better", the sound's end fixed), but
  nothing has been seen on a phone inside Instagram or uploaded to Meta, and there is no 1440x2560 render yet.
- **Apple's badge (2026-12-12).** He said yes to downloading it. The end card now has Apple's black "Download
  on the App Store" badge (`marketing/ad/assets/badge/`, from developer.apple.com, unmodified), "Free to
  download" above it, and Apple's credit line for use outside the U.S. The badge simply appears (Apple forbids
  animating it) and the check fails if anything enters its clear space.
- **Rendering needs the Mac awake.** With the lid closed on battery the Mac wakes for 45 seconds at a time and
  Chrome's screenshots time out ("Page.captureScreenshot timed out"). It cost two hours before the sleep log
  (`pmset -g log`) showed it. Not a Chrome or page problem.
- **Stand-in:** the music only (Nadav picks a track, or keeps this one).
- **Still his to decide:** a women's version (the demo closet is mostly menswear), the music, budget and
  countries. Before it runs: render at 1440x2560 (`SCALE=1.3333333`), check it on an iPhone in Reels and Stories.
- **The pipeline:** pushes that only touch `marketing/**` start no run, like notes.

## 1.0.2 is cut (2026-12-10)

- **Nadav, after testing β build 183 on his iPhone ("It worked"): "No more bugs for now, release".** Tagged
  `v1.0.2` on `bd0602a` with `make release VERSION=1.0.2`, after `make lint test` and `make verify-release` passed
  here on that code. 1.0.1 was tagged and uploaded the same day but never submitted; 1.0.2 replaces it.
- **In it, against 1.0.0 in the store:** 1.0.1's changes (the example before the first photos, one AI screen,
  shorter Settings, adding a piece while its studio photo is made), the reason under a failed studio photo, the
  hold's app half (a studio photo that didn't arrive is picked up, counted once), and colors from the studio photo.
  The proxy it needs is already on production (the hold, the totals, tagging at 500).
- **The pipeline:** the tag's run is 185 (checks, then the production approval, then the upload). The `main` run
  the release commit started (184) was cancelled by the session to leave GitHub's scarce Macs to the tag's run; its
  checks were the same and its β build wasn't needed.
- **Run 185's checks went green on the third try (18:33 UTC), two hours after the tag.** First try: the job hit
  its 45-minute limit. Second: "not acquired by Runner". Third: passed in 25 minutes. Both failures were GitHub's
  Macs, no test failed.
- **Nadav approved; Release build 185 (1.0.2) is uploaded to App Store Connect** (18:42 UTC; the job took 5.5
  minutes). That is the rewritten pipeline's Production job working end to end on its first tag.
- **Nadav's steps:** approve the production deploy in GitHub Actions once the checks are green; in App Store
  Connect add the "Other Diagnostic Data" row to App Privacy ([APP_PRIVACY.md](APP_PRIVACY.md)), make version
  1.0.2, pick the build, paste "What's New" from [store/APP_STORE_LISTING.md](store/APP_STORE_LISTING.md), submit.
- **Submitted for review (Nadav, 2026-12-10):** he added the "Other Diagnostic Data" row to App Privacy, made
  version 1.0.2 with build 185, pasted "What's New", the description's last section and the App Review notes, and
  submitted.
- **Not verified:** the Release build on a phone; whether Apple's processing mail brought a warning; what App
  Review says. Once it is live: check the store page shows 1.0.2, and that the phone with the brown jacket lists
  it as brown after updating.

## The pipeline: β uploads alongside the checks (2026-12-10)

_Superseded on 2026-12-14: β now waits for the checks (see "β waits for the checks")._

- **Why:** Nadav: "Is there a way to make the deployment process any faster? I feel like it takes a lot of time",
  then "Yes make it more efficient". A push took about 40 minutes to reach TestFlight (21 to 25 of them the app's
  tests), pushes queued behind each other, and GitHub dropped two upload jobs that day.
- **What changed** (`.github/workflows/pipeline.yml`, [RELEASE_PROCESS.md](RELEASE_PROCESS.md)): a new `beta` job
  uploads Staging on a push to `main` without waiting for the checks; `deploy` is Production only and still needs
  the checks and the approval; a push of only `docs/**`, `.md` or `site/**` starts no run; a newer push to `main`
  cancels the older run. Written by the session (config), checked by Codex: its finding that a run started by hand
  could cancel a push's run is fixed (the group is per event).
- **Not verified:** the Production path, until the next tag (its steps are the old ones, with the conditions made
  fixed values). Why the app's tests take 21 to 25 minutes on GitHub's Mac wasn't looked at.
- **Run 182 failed on GitHub's simulator, not on a test** (e07db59, which changed no Swift): "FitMe encountered an
  error (The test runner hung before establishing connection)" after two "unable to connect to
  com.apple.instruments.deviceservice.lockdown - timed out after 120 seconds".
- **Where the app tests' 21 to 25 minutes go** (run 179's log, a green run): about 10 minutes building from nothing,
  about 8 minutes of silence before the first test that ends with the same "lockdown ... timed out" line, and about
  5 minutes of tests. So the simulator's start costs a third of the step and sometimes the whole run. To try next
  (a pipeline change, so not while a β upload is in flight): boot the simulator and wait for it
  (`xcrun simctl bootstatus <name> -b`) in its own step before `make test-app`; then see whether the gap goes.
- **GitHub's Macs were slow to pick jobs up all day** (`runs-on: xcode-27`): 183's β job sat queued for over 12
  minutes with a free slot. Until that is normal again the new setup's 7 minutes can't be confirmed.
- **β build 183 (1.0.1) is on TestFlight** from `d9e572a`: the hold's app half, colors from the studio photo, and
  the 1.0.1 changes. Its upload job was dropped twice-over by GitHub (see above) and went through on a re-run of
  the cancelled job at 16:14 UTC, in 7 minutes once a Mac took it. The checks of the same run passed. **Nadav
  tests it before 1.0.2** ("Test first"): start a studio photo, close the app, reopen, the photo arrives; the brown
  jacket lists as brown. **He tested β build 183 on his iPhone the same day: "It worked."** That is the first run of
  the hold's app half with App Attest and on a real phone. Not known here: which of the two checks he ran, or on
  which piece. "What's New" in the store listing is written for 1.0.2; the release waits for his word.
- **Mind:** a β build can now be out from a commit whose checks fail on GitHub; read `gh run list` after a push as
  before. Docs-only pushes show no run at all.

## Usage totals: what the AI is used for and roughly what it costs (2026-12-10)

- **What it is** ([DECISIONS.md](DECISIONS.md), 2026-12-10): the proxy keeps a record per UTC day across every phone
  (`server/claude-proxy/src/totals.ts`, stored by `DailyLedgerObject`), an hourly cron copies it to Workers KV
  (`STATS`, key `totals`), and `make usage ENV=staging|production` prints it: per day, per month, and this month by
  feature, with an estimated cost. Nothing in it names a device.
- **How it was made:** planned with Codex, written by the builder tests first, reviewed here line by line and by
  Codex. Fixed after review: `seenDay` only moves forward (a phone was counted twice around midnight); the studio
  count runs alongside the judge instead of in front of it; the script lists the key before reading it, so a broken
  namespace is an error and not "no data yet"; the by-feature table; unpriced models listed per month.
- **Checked:** `make lint test` (the proxy's 269 tests) and `make verify-release` on the final code. The five model
  prices against Anthropic's pricing page, read by this session on 2026-12-10. **On staging** (version
  `fe717ab0-2015-4a05-80b4-c2224cb2aaf2`): one studio photo from the Simulator landed as before (`same`, receipt
  `received`, no `totals` failure logged); the 14:00 UTC cron wrote the snapshot; `make usage ENV=staging` printed
  1 phone, 1 new, 1 studio request, 1 image, 2,974 tokens in and 15 out (the log's `judge_tokens` 2989), $0.05.
  Before the cron ran, the script printed its one "no totals yet" line.
- **Not verified:** a Claude feature request (tag, stylist, bag, chat) counted on staging, unit tests only; a
  fallback reply's `usage.iterations` from the real API (documented shape only); a pickup counted on staging; the
  90-day pruning over real time; production.
- **Production (2026-12-10, on Nadav's "Yes"):** deployed, version `d6ce59bb-e569-4ab3-9c06-220b17c592ea`, with
  `STATS` (the namespace "fitme-stats-production") and the hourly cron. Checked with curl: the receipt route still
  answers 401 `attestation_required` without proof, a bad body 400, an unknown path 404. The 15:00 UTC cron ran and
  wrote an empty snapshot (`{"written_at":"2026-12-10T15:00:24.000Z","days":{}}`): no phone used the AI in the 49
  minutes between. `make usage` then says "No AI use recorded on production yet". **Not verified: a real phone's
  request counted on production.** Every existing phone counts as new once.
- **The tagging limit is 500 a month per phone on production** (was 200; Nadav: "Raise", after the phone with the
  big closet got "You've used this month's AI allowance" on Add details on 2026-12-10). One value in
  `wrangler.toml`, deployed as version `b67a8fbe-2fdc-4f3f-831c-ff3f8cd9ac56`. Staging stays 200. Not verified from
  that phone. Estimated here at 1 to 2 cents a tagging, not measured; the totals will show it.
- **The policy page's publish failed once** for this push (Pages run 14: "No artifacts named github-pages", GitHub's
  side). Re-running the failed job made it worse (two artifacts in one run); a fresh `gh workflow run pages.yml`
  (run 15) published it, and the live page has the totals sentence. Use a fresh run, not a re-run.
- **Two β uploads didn't happen on 2026-12-10**: the Deploy jobs of runs 180 and 181 were cancelled after their
  tests passed. 181's says "The job was not acquired by Runner of type hosted even after multiple attempts" (no
  GitHub Mac took it in 15 minutes; GitHub's side, the same hour as the Pages failure). 178 was cancelled whole
  when a newer push queued behind a running one. A run takes about 40 minutes, 21 to 25 of them the app's tests. Changed the same day: see "The pipeline" above.
- **Known, left alone:** the whole 90-day record is one value in the daily object, rewritten per request (about
  1 KB a day; SQLite-backed objects take it); `messages()` waits for the count before replying (two object calls);
  the snapshot is up to an hour old; prices are constants that go stale; `npx wrangler deploy --env production`
  run by hand skips `check-deploy.mjs` (it only guards placeholders, and there are none now).
- **Seen on the way:** `StudioAttemptTests.anAttemptGoneIsReplacedOnceMarked` indexes an array inside `#expect`
  (line 229), so when its precondition fails it crashes the test host instead of failing (two crash reports from
  the builder's work in progress). It passes now; worth a `#require` on the count next time that file is open.
- **The live landing of studio colors is now checked:** the same Simulator run gave the black cami its studio colors
  (`#222223`, the phone's `#121926` kept in `phoneColors`).

## A piece's colors come from its studio photo (2026-12-10)

- **The bug** (Nadav's recording): a "Brown leather biker jacket" showed three blue swatches and sat under the
  closet's "Denim blue" filter. He confirmed it was photographed worn. `ImagePipeline.cutOut` measures colors over
  everything lifted inside the piece's box, so the cami and jeans worn with it were measured too. The engine scored
  outfits with those colors as well.
- **What changed** ([DECISIONS.md](DECISIONS.md), 2026-12-10): a kept studio photo's cut-out is measured
  (`ImagePipeline.colors(ofCutout:)`, the ordinary sampler and extractor) and becomes the piece's colors in
  `StudioPhotoMaker.land`; the phone's palette is kept in the new `phoneColors`. Pieces that already had a studio
  photo are re-measured once at launch (`CaptureModel.repairColorsFromStudioPhotos`: no `phoneColors`, no
  `productURL`, not judged by metal; all measured first, then written together). `ItemDetailView` writes back
  through `ItemRecord.applyEdits`, and `confirm` takes the draft's colors, so a copy made before the drawing landed
  can't put the old palette back. Insights' task key includes colors.
- **How it was made:** planned with Codex, written by the builder tests first, reviewed here line by line and by
  Codex. Fixed after review: the repair applies its writes together (Today would otherwise search once per piece);
  a draft added to the closet while it was measured is found again by id; every kept cut-out is measured and the
  metal rule is decided when it lands.
- **Checked:** `make lint test` and `make verify-release` on the final code. In the Simulator, the launch repair on
  the test closet's five kept studio photos: the trench coat went from three beiges to one main beige, both denim
  jackets stayed blue, the black skirt black; run again on the final build after putting two pieces back.
- **Not verified:** the jacket itself (her closet isn't here); a drawing landing live with its colors (unit tests
  only at first; checked later the same day, see "Usage totals"); the Colors row updating while a piece's screen is open; a real
  iPhone.
- **Known, left alone:**
  - Shoes seen from above measure their insoles: the black ballet flats came out brown first, from the studio photo
    as from the phone's. Pixel measuring can't tell; asking Claude for the colors at tagging would.
  - A piece photographed worn that has no studio photo keeps its mixed colors.
  - Learned color pairings stay under the families a piece had when an outfit was liked or worn; taking a like or a
    wear back afterwards subtracts from the new families. The same already happens after a shop photo. Nadav: this
    closet is new and nothing was liked yet.
  - A second "Make a studio photo" now picks its background from the studio colors.

## The hold, app half: a studio photo that didn't arrive is asked for again, not redrawn (2026-12-10)

- **What changed** ([DECISIONS.md](DECISIONS.md), 2026-12-10): each try carries an attempt (`StudioAttempt`, stored
  on `ItemRecord`/`CaptureDraft` as `studioAttempt`); `StudioPhotoMaker.ask` asks again while the proxy is still
  drawing, once after no answer, and at launch (`lostJobs`); `ProxyStudio.received` tells the proxy once the reply is
  saved. With the proxy half (below) a drawing lost on the way is no longer counted twice.
- **How it was made:** brief checked with Codex, written by the builder tests first, reviewed here line by line and
  by Codex twice. Fixed after the first review: a dropped reply is confirmed only after the change that dropped it
  is saved; a 5xx without an error type is "no answer", keeping the attempt; a launch with studio photos off keeps
  the attempt; the in-progress limit covers the proxy's whole window (48 asks).
- **Checked:** `make lint test` (the engine's 407 tests, the app's suite "Test Succeeded", the proxy's 232) and
  `make verify-release`, run here on the final code. In the Simulator (iPhone 18 Pro Max, the Debug build against
  staging): tapped Make a studio photo on a skirt, killed the app 3 s later (the piece was pending with its attempt
  on disk), reopened it 6 s after that. The staging log shows one drawing (`same`, then `studio_receipt` `stored`
  after the 20 s wait), four `in_progress` answers 5 s apart, one `held` pickup, and the receipt (`received`). The
  piece was `done` with its studio photo 30 s after reopening. One drawing was made and counted.
- **Not verified:** a real iPhone, and App Attest (the Simulator signs with an install ID); backgrounding instead of
  killing; the connection dropping mid-request; a gone attempt and its replacement against the real proxy (unit
  tests only); the 24-hour expiry; production with a real phone.
- **Known, left alone** (Codex's second review; each can cost one more counted drawing in a rare case, none loses a
  photo): a replacement attempt that got no answer loses its mark, so a later tap may replace it again (a tap is the
  owner's ask); turning studio photos off during the seconds an ask is being signed clears the attempt; a failed
  save right before re-asking a kept attempt clears it. Also: a reply dropped because the piece then held a shop
  photo is confirmed to the proxy, so an Undo afterwards fails the piece and a new try is a new drawing; after a
  `401` re-attest the proxy sees a new device and draws the attempt again.
- **Each ask re-sends the crop** (the proxy checks it is the same request), up to 48 times while a drawing is in
  progress. Only the proxy receives the repeats. The privacy texts say the photo may be sent again without a tap.
- **Release order:** the proxy half is already on production, so an app build with this can ship. Nothing here is in
  an App Store release yet; it reaches the β build with this push.
- **Next:** nothing queued for the builder; Nadav has more bug fixes to send, and 1.0.2 waits for his word.

## The server holds a studio photo the phone didn't confirm: proxy half (2026-12-10)

- **What Nadav asked:** "Hold their images only if it failed reaching the phone", for "24 hours".
- **What changed** ([DECISIONS.md](DECISIONS.md), 2026-12-10), in `server/claude-proxy` only: a studio request may
  carry `attempt` (a UUID per try). The device's ledger keeps a small marker per attempt (`src/attempt.ts`,
  `DeviceRules.beginStudio`); after the reply the proxy waits 20 s for `POST /v1/studio/received`, and without it
  stores the reply in Workers KV (`HELD`) for `STUDIO_HOLD_HOURS` (24). The same attempt again gets it with no use
  taken, no Google call. Requests without `attempt` (every app build so far) are unchanged.
- **How it was made:** planned with Codex, written by the builder, reviewed here line by line and by Codex. Fixed
  after review: a miss in KV within 2 minutes of storing is "in progress", not "gone"; the wait is 20 s, not 25, so
  storing has 10 s; a failed wait still stores; a throwing daily-image count gives the claim back.
- **Deployed: staging** (version `c3ac753f`, KV namespace "fitme-held-staging") **and production** (version
  `5e2c27b8`, namespace "fitme-held-production", 2026-12-10 on Nadav's "Go ahead"). The App Store app sends no
  attempt, so production behaves as before for it until an app build with the app half ships.
- **Checked on production after the deploy,** with curl and no proof of a phone: the receipt route answers 401
  `attestation_required` (also with an install ID, which production refuses), 400 for a body that isn't one attempt;
  `/v1/messages` and an unknown path answer as before. **Not checked there:** any request from a real phone, since
  production takes App Attest only. The first studio photo made with the App Store app after the deploy is the test.
- **Checked:** `make lint test` (the engine's 407 tests, the app's suite, the proxy's 232) and `make verify-release`.
  On staging, with the app's example photo and curl:
  - a request cut off after 4 s: asked again with the same attempt it answered 409 `studio_in_progress` twice, then
    200 with the drawing; one key in KV with an expiry; the receipt answered 200 and the key was gone; the attempt
    again answered 410 `attempt_gone`;
  - a request received whole, then its receipt: nothing left in KV, the attempt again 410;
  - a request without `attempt`: 200 as before.
- **The staging log** of those requests was read afterwards: `in_progress` twice, the cut-off request `different`
  then `studio_receipt` `stored`, the pickup `held` then `received`, `gone` after each receipt.
- **Not verified:** KV's own expiry after 24 hours; a disconnect
  with more than 30 s of drawing left (Cloudflare stops the work: the attempt turns "gone" and the app pays for a
  new one; a known limit); App Attest callers (staging was tested with an install ID); what the app does with any of
  it, since **the app half isn't written**.
- **The app half** is the section above.
- **Privacy texts** for the hold and for the automatic second send are in `site/privacy.html` and
  [APP_PRIVACY.md](APP_PRIVACY.md); by this session's reading the App Store Connect answers don't change.
- **Usage tracking:** Nadav chose "Totals only"; built, see "Usage totals" above.
- **CI:** runs 175 and 176 failed lint on one `if` with its body on the same line, which SwiftFormat 0.64.7 (the
  older runner image) rejects and 0.64.8 accepts. `5c7089a` wraps it. Don't write one-line `if` bodies.

## 1.0.1's first CI run failed on formatting (2026-12-10)

- GitHub is rolling out a new `xcode-27` runner image (20261207) with SwiftFormat 0.64.8; the older image has
  0.64.7. The `v1.0.1` run landed on a new runner and failed lint on 13 files that 0.64.7 accepts, while the same
  commit passed on `main` on an old runner.
- `f8985e0` reformats those files so both versions accept them (checked with 0.64.5 and 0.64.8 here), and the
  failed job on the tag was re-run. The tag itself (`ec0b6da`) still has the old wrapping: if its re-run lands on a
  new runner again, re-run it once more or release 1.0.2 from `main`. Never move the tag.
- SwiftFormat here is now 0.64.8 (`brew upgrade swiftformat`).

## Apple couldn't verify this iPhone (2026-12-12)

- **Reported:** Nadav sent a screenshot of the add-clothes inbox during a batch: two rows said "Apple couldn't
  verify this iPhone just now (code 0). Try again in a minute." and "(code 3)", six rows around them were ready,
  one was still processing. His words: "This keep happening". Retry on a failed row works; nothing is lost.
- **What the message is.** Every request to the proxy is signed on the phone by Apple's App Attest service
  (`DCAppAttestService.generateAssertion`), which proves a genuine copy of the app sent it. The number is Apple's
  `DCError` code: 0 is `unknownSystemFailure`, 3 is `invalidKey`, 4 is `serverUnavailable`. The text comes from
  `CaptureModel` (`case let error as DCError`); it is unchanged.
- **What the code did.** `ProxyAccess.headers(for:)` (`FitMe/Services/Claude/ClaudeAccess.swift`) is an actor
  method that suspends while Apple signs, so signatures overlapped: a batch tags three photos and draws three
  studio photos at once, up to six. A `DCError` was thrown straight to the row; `SignedRequest` retries only the
  proxy's refusals (409 `assertion_replayed`, 401 `attestation_failed`). And a key Apple no longer has (the
  Keychain outlives deleting the app; the App Attest key does not) failed with code 3 on every request, forever.
- **The cause is not proven.** Codex, on the plan, pointed to an Apple engineer's statement that assertions are
  made on the device and are not rate limited. Overlap is the likeliest explanation of two bad rows among six good
  ones, not an established one. That is why every failure is now logged (below).
- **What changed, all inside `ProxyAccess`:**
  - **One signature at a time.** A first-come line owned by the actor (`isSigning`, `line`). A cancelled request
    leaves the line at once.
  - **A failure that can pass is tried again:** codes 0, 4 and 3, twice more with the same key, after 0.4 s and
    1.2 s (`retryWaits`). The wait is spent out of the line, so other requests sign meanwhile. Anything else is
    thrown at once.
  - **A key is replaced only on strong evidence:** three `invalidKey` in a row for the same key, no signature
    made with that key in between, and the key still the stored one. Then the stored key is deleted and a new one
    registered. **Once per app launch** (`hasReplacedKey`): if the new key is lost too, requests throw code 3.
  - **Why so strict:** the proxy keys a phone's record by its key. A new key is a new device there: a fresh
    monthly allowance, a new "first seen" day in the totals, and a studio photo held for the old key is not found
    (an attempt resumed under the new key can draw once more).
  - **Other requests follow a changed key** instead of failing, at most three times each (`keyChangesFollowed`);
    past that the request throws Apple's last failure, or code 0 if Apple never failed (a made-up code so the row
    offers Retry; the log line "key kept changing; giving up" tells it apart).
  - **Registration:** the shared registration stores the key before any waiting request sees it. `attestKey` is
    retried twice on `serverUnavailable` with the same key and challenge, as Apple advises.
  - **Logs** (`Logger.claude`, public, no key material): every failed `generateKey`, `attestKey` and
    `generateAssertion` with its code and try number; each retry; a key replaced; a request that gave up.
- **Not changed:** the Simulator's install-ID path, `forgetDevice`, `SignedRequest`'s 409/401 handling, the
  proxy, every user-facing word, and the three-at-a-time limits in `CaptureModel` and `StudioPhotoMaker`.
- **How it was made:** I traced the code and wrote the brief; Codex critiqued the plan (the cause is unproven,
  what a new key costs on the proxy, how to queue without holding the line); the builder wrote it tests first.
  Then both reviews. Mine found that replacement was limited per request, not per phone (a batch could have
  registered a device per photo). Codex's found a request that threw code 3 when the key had been forgotten while
  Apple answered, an unbounded loop following changed keys, a cancelled request that could still replace the key,
  and three tests that could pass for the wrong reason or hang. All fixed by the same builder.
- **Tests:** `FitMeTests/AppAttestRetryTests.swift` (17 tests) with fakes in `FitMeTests/AppAttestFakes.swift`
  (a fake Apple service whose calls a test can script, lose keys for, and hold open). The six older tests in
  `ProxyAccessTests.swift` are untouched and pass.
- **Checked here:** `make lint test` (407 engine tests, 269 proxy tests, the app suite) and `make verify-release`
  pass on my own run after the last change.
- **Not verified:**
  - **Nothing here has run against Apple's real service.** The Simulator has no App Attest. Whether one at a
    time plus retries cures what Nadav saw needs an iPhone.
  - Two tests detect "this request has reached signing" by counting Keychain reads, so they are tied to where
    `ProxyAccess` reads the key.
  - What the row shows if the Keychain itself fails while a key is stored or replaced (a `KeychainError`).
  - **The first push failed on GitHub (run 49014265844):** two tests waited for a count of `Task.yield()` calls,
    which ran out in a third of a second on GitHub's slow Mac. `settle` now waits by time (up to 10 s). No bug in
    the app code. Codex noted two tests that could still pass for the wrong reason under unlucky scheduling
    (`signsOneRequestAtATime` counts key reads, and a request can read twice; `aRequestCancelledInLineLeavesIt`
    may cancel before the request joins the line). Left as they are: they fail in the common case if the line
    breaks.
- **How to check on an iPhone:** install the β build from this push, add eight or more photos in one go, and
  watch for red rows. To see the cause if one appears: connect the phone to the Mac, open Console, pick the
  phone, and filter for "App Attest"; each failure names the call, Apple's code and the try.
- **Left alone on purpose:**
  - A phone with no stored key during an outage: each waiting request tries one registration and fails, as it
    did before.
  - The proxy cannot move a phone's record to a new key. If replacements turn out to happen in real use, that
    is the piece to build.
- **Release:** nothing is cut. It reaches the App Store only in a 1.0.3, when Nadav asks.

## Nadav's outfit batch of 2026-12-14: parts A to E

- **A, style clashes** (`0ff0308`) and **B, warmth** (the commit after it): see DECISIONS.md for both. Built by
  Opus (A) and Fable (B), reviewed by the session, Codex (sol) and Fable; `make lint test` and `make verify-release`
  pass on the session's own runs.
- **Held, not pushed:** both wait for the session's Simulator check, which needs Nadav to allow the iPhone 18 Pro
  Max in the Claude app's Simulator panel on the Mac mini (a reminder is set for 19:00 on 2026-12-14). Then check
  Today (ratings), "Outfits with this" for a fleece on a cold morning (a jacket over it; the two cold notes) and a
  hot casual day (shorts first), keep screenshots, and push.
- **Not verified yet:** none of it on screen; Nadav's real closet tags are guessed (his half-zip as a warmth-3 mid
  layer); the replay with his closet export waits for the export.
- **A failing app test can hang `xcodebuild` on the Mac mini:** the test host sits at 0% CPU symbolicating the
  failure and never prints it (one run sat 18 minutes). If `make test` stalls, that is what it means; stop only
  your own run.
- **D, the guide** (the commit after B): dress code 1 reads "Gym & lounge" everywhere, including the stylist's
  prompts ("gym & lounge dress code" in the picks, chat and capsule review). The guide's text is in
  `FitMe/UI/DressCodeGuide.swift`, each occasion line citing the engine rule it reflects; keep them true when a rule
  changes. Also held for the Simulator check: Today's chips row with the ⓘ, the guide sheet, the guide over the
  Closet filter (picks kept), "Gym & lounge" in the filter and editor at large text sizes.
- **E, "why this outfit"** (the commit after D): the engine's `OutfitScorer.reasons` (OutfitReasons.swift) says
  only what the scoring backs; `FitMe/UI/OutfitExplanation.swift` words it, at most two sentences. Three review
  rounds (the session, Codex, Fable) removed false sentences: colors named differently from the engine's buckets,
  "light enough" with a hoodie or suit jacket on, the rain jacket "coming off", trip days quoting the plan's
  midpoint (trips now say nothing about weather), taste credited on cold fallbacks, "dressed right" for an outfit
  the dress-code rules reject. Today keeps the context each suggestion, pick and swap was scored with. Held for the
  Simulator check: the line under the title, wrapping at large text, a swap, a trip outfit after editing a piece.
- **C, tagging** (the commit after E): the rule part only, in `ClaudeTaggingService.systemPrompt`. Sporty now goes
  by what a piece is designed for: running or gym shoes are sporty and formality 1 even worn casually; retro or
  lifestyle trainers worn every day (Onitsuka Tiger Mexico 66, Adidas Samba) are formality 2 and not sporty; a
  sports brand, performance fabric or a zip alone doesn't make a piece sporty. Formality 1 names the same pieces as
  the guide ("running tops, joggers, hoodies and sweats", plus running and gym shoes), and a test keeps the two in
  step. The prompt lives in the app, so no proxy deploy.
  - **Existing items keep their tags.** His Mexico 66 stays tagged sporty until he says yes to a re-tag or unticks
    Sporty in the editor. No engine guard for it (decided: it would hang on a guessed subcategory).
  - **Not verified yet:** no live tagging run (it costs credits; needs his yes); how the model tags his real
    trainers and half-zip with the new words.
  - **Open:** the two color misses (the brown wool shirt jacket read as Black, the lime Hokas as Beige) wait for
    his photos.
  - The builder's last test run hung in `xcodebuild` for 75 minutes (the hang above) and it ended its turn waiting
    on it; the session stopped both and ran the checks itself.
- **The Simulator check (2026-12-14, iPhone 18 Pro Max, demo closet):** A, B, D and E behave as built (screenshots
  kept on the Mac mini, outside the repo). It found everyday demo pieces reading "Gym & lounge" since D; Nadav chose
  "Fix first, then push".
- **Demo closet dress codes** (the commit after C): 11 everyday demo pieces move from 1 to 2 (four tees, cargo pants,
  denim shorts, sandals, canvas sneakers, puffer, fleece, rain shell), and Insights' white-tee staple too. The hiking
  boots and pants stay at 1: at 2 the boots led the demo's casual days. New tests pin the levels by name.
  - **Known, not fixed:** an outfit brought back after ✕ can stay out of Today's top five. Bring-back leaves the ✕'s
    color nudge to fade (learned taste is a faded sum; DECISIONS 2026-12-04), and with outfits tied near 100 that
    nudge plus Today's variety rule keeps it just out. It was already so on date, smart casual and work days; the
    test now checks that the outfit can be suggested again (not excluded, ranked by the generator).
  - **Engine question for later:** outdoor gear tagged Casual (2) ranks high on city casual days (hiking boots with
    jeans). Real closets can hit it; measure with the closet replay.
- **Heavy coats on mild days** (the commit after the demo fix): the Simulator check of the demo fix showed Today
  leading with a white tee under the black puffer at 15–22°, as a great match. Warmth only added up (1 + 5 fits what
  15° asks), and heavy coats were banned only from 16°. Now outerwear of warmth 5 is comfortable to 10° and warmth 4
  to 14° (judged at the day's coolest part; +4° for a water-resistant coat in rain), losing ground softly past it
  (0.7 within 4°, 0.2 beyond). Today on the demo is back to the Breton tee and denim jacket (Simulator, 2026-12-14).
  - **Left as decided:** a trip group still dresses for its coldest day (a 14° and a 15° day share a band); Codex
    flagged it, and the cut is far from the 62-point trip cutoff.
  - **Not changed, a matter of taste:** the fitness tracker is the watch on some casual outfits ("any watch
    elsewhere").
- **Batch 2, part 1: an item's colors can be set by hand** (Nadav, 2026-12-14: the brown jacket tagged Black, the lime
  Hokas Beige). The item screen's Colors row names the colors and opens a picker (a main color and an optional
  second, from the 19 named ones). The pick is kept apart (`ItemRecord.ownerColors`) and wins over the measured
  colors everywhere the piece is styled, shown and filtered; studio photos and the launch repair keep measuring but
  never replace it; "Use the photo's colors" clears it; a shop's photo from Find online clears it, and its Undo puts
  it back. A studio attempt still chooses its background from the measured colors. Inbox and Store Check unchanged.
  Checked in the Simulator (demo closet, larger text); not tried by hand: a studio photo landing with the picker
  open, Undo after a real shop photo, VoiceOver.
  - **Names:** brown shows as "Dark brown", as the app already names it; lime has no family of its own (yellow or
    green).
  - **Seen, not fixed:** just after launch Today can flash "Nothing in your closet suits this occasion and weather
    yet" before its suggestions appear (seen twice in the Simulator; existed before this batch).
- **Batch 2, parts 2 and 3: a style filter, and "sporty" shown as "Workout"** (Nadav: "Workout is good"). Filters in
  the Closet gain a Style section after Dress code, offering only the styles the closet has. The style is shown and
  told to the stylist as Workout ("Made for running, the gym or training"); the stored tag, the engine and the tagging
  prompt still say "sporty", so no piece's tags changed. The guide's Styles part opens with how a style differs from
  a dress code. Checked in the Simulator (filter, guide, item editor, larger text); not looked at: Your style's list
  and a stylist reply (covered by tests).
- **Batch 4 (Nadav's small UI batch):** a long-press preview on Insights' pieces (shared `ItemPreview`, also used by
  the trip packing list; a catalog staple offers "See examples", since a context menu with no action shows no
  preview); "Use today's weather" on Today when the temperature or rain was moved off a loaded forecast (also on
  Outfits with this, same card); and an optional back photo per item (`ItemRecord.backPhoto`, external storage; no
  cutout, studio, tags or colors from it), with a paged header and Add / Replace / Remove. Changes to a piece's back
  photo are ordered across screens (`BackPhotoChanges` in AppDependencies), so a slow pick can't undo a later
  remove. Simulator: Today and the item screen checked by the builder; the staple preview not seen (the demo closet
  has no gaps); the camera path not tried (no camera in the Simulator).
- **Batch 3 (2026-12-15):** Nadav: "usually a tee under an open shirt", a tee under a pulled-on long sleeve also
  works, a short sleeve over a long sleeve "sometimes"; Closet groups tops by sleeve. Nothing of his is re-tagged:
  an item's sleeve (sleeveless, short, long) and whether it opens at the front are read from its name and type
  (`Sleeve.swift`, `TopWords`); of his 64 tops only a mesh jersey can't be read. Re-filing his shirts as mid layers
  was rejected (they could no longer be worn alone). **Phase 1 is on main:**
  - An outfit may hold two tops, `top` (outer) and `innerTop`, kept outer-first in `items`, `id` and every stored
    `itemIDs`; every rebuild from ids goes through `Outfit(orderedIDs:item:)`. One-top outfits are unchanged.
  - `Layering.isAllowed`: an open shirt over a tee or tank by its words (short or sleeveless, not a polo, not tagged
    sporty, not a statement); casual, travel, date, smart casual and beach only; the pair's summed warmth within
    the day's top warmth, no slack; a jacket may go over it, a mid layer may not.
  - Pairs are searched on their own budget (`OutfitGenerator+Layered.swift`, half beam, at most 12 pairs, 60 when
    packing); packing prefers one-top outfits (`sparingTops`) and counts a slot's choices after that.
  - New hard rule: a top of warmth 3+ with shorts is refused (`Violation.warmTopWithShorts`); a skirt is fine.
  - Stylist chat still takes one top only.
  - Closet's Tops show Short sleeves / Long sleeves / Sleeveless / Other tops; the item screen has a Sleeves row
    (`ItemRecord.ownerSleeve`, written only by his choice).
  - Replay counts: on his 2026-12-14 export a pair shows on 43 of 154 searches and leads 4 (his black oxford open
    over a black tee, smart casual and date at 18°); the demo closet 35 of 114, leading 4.
  - Simulator (Staging, demo closet, 18° casual): "Chambray shirt with dark indigo jeans" with the grey marl tee,
    collage stacked shirt / tee / jeans, "Grey marl tee under the open chambray shirt", both swap pickers right.
  - Release-build timings (160 pieces): casual 18° 31→47 ms, date 12° 38→63 ms, a 7-day pack 824→1158 ms.
  - **Not verified yet:** on a phone; how often Nadav likes the pair it leads with.
  **Phase 2 is on main:** a tee under a pulled-on long sleeve (`Layering.Kind.pulledOn`): a henley or long-sleeve
  tee (warmth <= 2, no sportswear, buttons, knits or 3/4 sleeves by its words; the owner's sleeve wins) over a plain
  short-sleeve tee, main colors at least 0.25 apart in OKLab lightness; casual, travel and date only; only when the
  tee is needed (the rest of the upper body is below the coolest part of the day's lower bound) and the pair is a
  step under the warmest part's upper bound. Each kind has its own search budget (open shirt: Phase 1's, unchanged
  and pinned against a Phase 1 snapshot; pulled-on: 4 pairs, 20 unpruned, a quarter beam). The reason reads "White
  crew tee under the black henley". Replay: Nadav's closet shows it on 1 of 154 searches (open shirts unchanged at
  43, leading 4); the demo 2 of 114. The grid has no 11–17° day, where it belongs. Simulator: at 13° the Breton's
  outfits all wear a cardigan or jacket, which makes the tee unneeded, so a pulled-on pair wasn't seen on screen;
  its collage, detail and swaps are Phase 1's screens (checked), its sentence has an app test.
  - **Not verified yet:** a pulled-on pair on screen; whether it's too rare to matter on his closet.
  **Phase 3 is on main:** a short-sleeve tee over a thin long sleeve (`Layering.Kind.shortOverLong`, words in
  `ShortOverLongWords`): casual and travel, coolest part below 18° (`Kind.isWornInTheCool`, used by search and
  Rules), the long sleeve needed, inner up to warmth 2 and one formality step above the tee, no contrast check,
  its own budget like pulled-on. `OutfitGenerator.diversified` shows at most one and puts it after outfits of the
  same score (`withShortOverLongAfterItsTies`), and never the same two tops both ways round (`cannotBeShown`,
  any kind; a trip day's own outfit blocks its reverse but doesn't use the allowance). `suggest` refills from the
  search without taste when the list it chose is short. Today's swaps and Undo check the live list. The outfit
  screen labels two tops "Worn over" / "Worn under". The replay grid has a 15° day. One-top, open-shirt and
  pulled-on candidates are pinned against a Phase 2 snapshot (`ShortOverLongStabilityTests`). Replay on his
  2026-12-14 export: two tops on 55 of 172 searches, leading 11 (open shirt 52/8, pulled-on 1/0, short over long
  7/3; its three leads are "Outfits with this" for a jacket at 3° and 9°: black crewneck tee over the black
  waffle henley). Demo closet: 0 short-over-long. Simulator: "Worn over" / "Worn under" seen on the chambray and
  grey marl tee (18°).
  - **Not verified yet:** a short-over-long outfit on screen (the demo closet has none); whether Nadav likes the
    black tee over the waffle henley.
  - CI: Phase 2's "Lint & test" was cancelled twice at its 45-minute limit, the second time in its last step with
    everything before it passed (GitHub's Macs ran engine and app tests ~5 minutes slower each that day). With
    Nadav's yes the job's limit is 60 minutes (2026-12-15); `beta` and `deploy` keep 45. The first run with it
    (49528311035, `c57bbd5`) passed in 44 minutes and Deploy Staging uploaded batch 3 to TestFlight.
  Out of scope: the tagging prompt, the stylist chat suggesting layered tops.
- **Formal days (2026-12-15), the queue item after batch 4:** on his closet every Formal day was empty because he
  owns no dress trousers, dress shoes or tailored jacket (his tags are right; nothing re-tagged). Nadav: "Keep
  Formal strict"; "Show the outfits it can make and show a note". Built in five review rounds (builder Opus;
  Codex reviewed the plan and every round):
  - Engine: `Rules.occasionGap` (`OccasionGap.swift`) says what an occasion lacks whatever the weather, read from
    the rules (`isWearable`, then a pruned search of outfit shapes against `violations` without the weather
    rules); laundry is named apart. A 50-shirt closet that can't be dressed is answered in ~0.15 s (was 304 s).
  - `OutfitGenerator.suggestions` returns the outfits and the gap. With the strict search empty, the basics
    there and a gap, it tries the stand-in table (`StandIns.swift`, see DECISIONS) and marks the outfits
    `standIn`. `strictSuggestions` stays for the property "a gap means the strict search finds nothing".
  - Today and "Outfits with this": the note above the outfits; "Closest you have" instead of a grade on cards
    and swap options; the detail starts "Not Formal: ..." and has no occasion badge; wear and heart store no
    occasion (a saved one stores `""`); no stylist section. A detail edits only the list it was opened from (a
    token per search and per stylist answer); swaps never drop the asked-for piece, which has no Swap button;
    swaps never repeat an outfit already in the list. A piece swapped in a stylist pick replaces its reason with
    "You swapped a piece of the stylist's pick."
  - Replay: a gap day with stand-ins is a "closest outfits" entry, explained only when the basics are there; its
    outfits are checked under the occasion they were found as. His 2026-12-14 export: 12 closest-outfit entries
    (all Formal, as Date: an oxford shirt with charcoal trousers and sneakers), nothing
    unexplained. Women's test closet: its 24 Sport and Hike days now show casual stand-ins.
  - Checks (planner): `make lint test` (engine 744 tests, proxy 269, app passed, replay gate passed) and `make
    verify-release`, on the final code. Simulator (demo closet, both dress shoes in the laundry, Formal 18°):
    "Your dress shoes are in the laundry." above the cards, "Closest you have" on cards and swap options, "Not
    Formal: your dress shoes are in the laundry." first in the detail, no stylist section; "Outfits with this"
    for the denim jacket shows no Swap on the jacket.
  - **Not verified yet:** on a phone; the detail's swaps disappearing when a new search lands while it's open
    (model tests only); a cold stand-in note on screen (tests only).
  - Follow-ups: closest outfits rank by the stand-in's own score (a dry 32° Formal day on his closet leads with a
    knit polo and cargo shorts; done the same day, next bullet); a stylist pick swapped into the same clothes as a suggestion can show different
    extras on the two cards (Codex, last pass; the stylist is off on his phone); the ordinary cold note reads the
    controls while a new search runs; "the Black leather jacket" is capitalized mid-sentence in the weather reason,
    like "breton" is lowercased.
- **Closest outfits, closest to the occasion first (2026-12-15):** Nadav: "Dont rank it from dressiest first, rank
  it to whatever fits the occasion", then "Closest to Formal first" ("shirt with trousers leads, the usual score
  breaks ties"). Plan reviewed by Codex; built in three rounds (builder Opus; Codex reviewed each):
  - Engine: `OutfitGenerator+Closeness.swift` (`Occasion.formalityDistance(of:)`, the beam guide `Closeness`,
    `chosen`); `shownOutfits(..., closestTo:)` runs the usual and the closeness-guided searches and merges them;
    `diversified` moved to `OutfitGenerator+Variety.swift` (lint's file and type limits) with a `level:` that
    keeps a less-close outfit behind a closer one; the cold note's check tries the guided search too. See DECISIONS.
  - Tests: `StandInOrderTests` (14), one in `TodayStandInTests`; each new one shown to fail on the old code or on
    the part it guards removed.
  - Checks (planner): `make lint test` (engine 758 tests, proxy 269, app passed, replay gate passed) and `make
    verify-release`. His export replayed: every Formal day now leads with one of his formality-4 shirts and
    trousers or chinos (32° dry was a knit polo and cargo shorts). Simulator (demo closet, both dress shoes in the
    laundry, Formal 36°): the laundry note, "Closest you have", every card with grey wool trousers; the lead is a
    rust knit polo with tan sandals (polo and oxfords are all formality 3, so the Formal score broke the tie and
    the heat favours sandals).
  - **Not verified yet:** on a phone; whether Nadav is happy with sandals or a knit polo leading a hot Formal day.
  - Follow-ups (ROADMAP): the guided search's look-ahead (paired tees, shoes it can wear, a blazer added later).
- **The Mac mini as CI runner (plan only, 2026-12-15):** Nadav asked for a plan ("Plan that"), then for a version
  with the repo in a free GitHub organization ("60 min + org"). The plan, reviewed by Codex, is in the session's
  scratchpad and was posted to him: prove in a throwaway repo that a free org's runner group can be limited to
  `pipeline.yml` on main; keep the old Pages links alive from his user site first (Pages isn't redirected, and the
  app has the privacy and support URLs built in); his steps are creating the org and the site repo, transferring,
  the runner group, and the `ci-runner` user and registration. Nothing is changed until he says yes.
  - **Step 1 passed (2026-12-15):** in his free org `Nadav-Krashin-Org`, the Default group limited to
    `runner-test/.github/workflows/allowed.yml@refs/heads/main` (his setting). A test runner on the Mac mini
    (official v2.339.0, checksum checked, label `runner-test`): `allowed.yml` on main ran on it; `other.yml` on main
    and `allowed.yml` from a pull request stayed queued, also after the runner was free. Runs cancelled, the
    runner removed, `~/runner-test` deleted. Left for him: deleting the `runner-test` repo, and taking back the
    `admin:org` scope he added to this Mac's `gh` login (`gh auth refresh -h github.com -r admin:org`). Steps 2-4
    wait for his yes. This Mac already runs another runner as a service from `~/actions-runner` (not set up
    here, not touched).
  - **The repo moved (2026-12-15):** Nadav transferred it to `Nadav-Krashin-Org/fitme` after the ranking fix's
    Staging build 205 reached TestFlight. Secrets (`ASC_*`), the `APPLE_TEAM_ID` variable, the three
    environments and their rules, Actions permissions and the approval rule for first-time contributors all
    came across unchanged (compared by
    name before and after). This checkout's `origin` points at the new address. Pages moved to
    https://nadav-krashin-org.github.io/fitme/ (old address 404s: GitHub doesn't redirect Pages). Nadav chose
    to change the links rather than keep the old address ("only like 3 people installed the app"): the app's
    privacy and support links, the pages' "open an issue" links and the docs now use the new address. Builds
    before this change link to a page that's gone. App Store Connect is his: the Privacy Policy URL can be
    changed now (App Privacy); the support and marketing URLs only with the next version.
  - **The runner group** now allows only `Nadav-Krashin-Org/fitme/.github/workflows/pipeline.yml@refs/heads/main`
    (runner-test removed from it). The `ci-runner` user, its runner and the workflow switch are next.
  - **The main account's home folder is owner-only** (`chmod 700 /Users/atlas`, Nadav's yes, 2026-12-15): it
    was 750 with group `staff`, which every standard account is in, so `ci-runner` could have read most of it,
    `~/.claude` included. Not yet checked from inside `ci-runner` (that account didn't exist yet).
  - **The FitMe runner is registered** (`mac-mini-fitme`, labels self-hosted/macOS/ARM64/`fitme-mini`, group
    Default; official v2.339.0, checksum checked; updates itself). Registered from atlas with a token the `gh`
    login fetched (never printed), in `/Users/Shared/fitme-runner` (atlas only, 700), with a clean `.path`, the
    login item for `ci-runner` prepared, and `/Users/Shared/fitme-runner-handover.sh`. Nadav runs that script
    with sudo (it creates the standard account `ci-runner`, refuses an admin one, moves the runner into its
    home, installs the login item, checks it can't read `/Users/atlas`), then logs in as CI runner once and
    switches back. Done the same evening: the script ran, and the runner was online as `ci-runner`
    (fast user switching had to be turned on first; it was off). The Mac logs in to atlas
    automatically after a restart but not `ci-runner`: after a restart the runner is offline until someone
    logs in as CI runner. No workflow uses `fitme-mini` yet.
  - **Switching back from CI runner froze the screen twice (2026-12-15/16):** after logging in as CI runner
    (fast user switching), switching back to atlas left the Dell on a frozen login spinner, then black; the
    logs show atlas's session on the console and unlocked, with WindowServer's "Failed to select session"
    right after. Both times only a restart helped (the second a forced one). Nadav was told not to log in as
    CI runner again; the runner is offline and unused.
  - **The runner now starts at boot without a login (2026-12-16):** Nadav ran
    `/Users/Shared/fitme-runner-daemon.sh` with sudo. It first booted an iPhone 18 Pro (iOS 27.2) Simulator as
    `ci-runner` inside that account's own background session (`launchctl asuser`; nobody logged in), then turned
    off the login item (`….plist.disabled`) and installed `/Library/LaunchDaemons/actions.runner.Nadav-Krashin-Org.mac-mini-fitme.plist`
    (UserName `ci-runner`). The runner came online with nobody logged in as CI runner. Nobody needs to log in
    to that account again. Not verified yet: that it comes back by itself after a restart.
  - **The checks run on the Mac (2026-12-16; Nadav: "Yes, build it"):** 9763fcb adds the switch (repo variable
    `MAC_MINI_RUNNER`; plan reviewed by Codex, then the diff by me and Codex: two of four findings taken, a
    sweep step of its own for leftover Simulators and a 25-minute limit on the Mac's app tests; rejected: runtimes
    lacking `platform` (they have it) and keeping hosted on `@v5` with a saved token). Switch off: run 49737001103
    hosted as before, Staging build 207. Switch on (f27178b): run 49745447203, "Lint & test" on `mac-mini-fitme`
    in 8 minutes (45 on GitHub's Mac), app tests on its own Simulator in the daemon, Staging build 208. How to
    turn it off is in RELEASE_PROCESS. Not tested: re-running a job queued for an offline Mac after switching off.
- **The closet replay** (`make closet-replay FILE=<.fitmecloset> OUT=<folder outside any checkout>`): runs every
  occasion at 3/9/18/25/32°, dry and in rain, plus "Outfits with this" for each mid layer and jacket at 3° and 9°,
  on the export and on the demo closet, and writes `closet-replay.md` (owner-only) with six kinds of finding and what
  each day leads with. The terminal gets counts only. The engine half (`ReplayGrid`) runs in CI on the fixture and
  women's closets; since 2026-12-15 CI also runs the Mac tool's check (`make test-replay`, step "Closet replay
  check"): the demo and women's test closets (`Packages/FitEngine/Tests/FitEngineTests/Fixtures/womens-closet.json`)
  through the app's exporter and the replay, failing on any finding `ReplayGrid.Result.unexplainedFindings` returns;
  first a shoeless copy of the women's closet must fail, so a gate that stopped failing is seen. It never takes a
  file. About 10–40 s of CI. An interrupted run can leave an owner-only `fitme-closet-replay-*` folder in the
  temp folder. Run on his export of 2026-12-14 (an older schema, migrated in the private copy): 160 pieces, 154
  searches, nothing flagged except no outfit on any Formal day. Not tested: a store needing migration in the
  self-check (building one failed four ways; see the builder's notes in the commit).
- **CI and the Mac mini's formatter:** the runner's swiftformat is newer than the Mac mini's 0.64.8 and flagged
  one-line if bodies that passed here (fixed in 21160ab). Updating the Mac mini's copy is a download: asked Nadav.
  The next run's "Lint & test" was cancelled after 15 minutes without starting (no logs); rerun.
- **Left:** the leftovers on the roadmap.

## CI boots the Simulator early (2026-12-14)

- **Asked:** Nadav said "Yes, try it" (through the FitMe channel) to winning back push-to-TestFlight time, which
  rose to about 31 minutes when β began waiting for the checks.
- **What changed (`eebae5b`):** `checks` gets "Start the Simulator" right after Xcode is selected (finds the
  device `make test-app` would pick, `make print-simulator`, by UDID in the newest iOS runtime, and boots it) and
  "Wait for the Simulator" (`simctl bootstatus -b`) just before the app tests, which then run on that UDID. Both
  steps are best effort and time-limited (2 and 3 minutes): on any failure the app tests run exactly as before.
  Nothing about what the tests decide or what the deploy jobs wait for changed. Written by the session; Codex
  checked the plan and reviewed the change (both its findings, a time limit on the start step and `pipefail` on the
  device lookup, are in). Tried on this Mac: the start step (cold, already booted, unknown name), the wait, and
  `make test-app` on the UDID (passed).
- **Run 190** (49238747833, green, β uploaded): the Simulator booted in 16 s and was ready 12 s into the wait; the
  app tests took 12.1 min against 15.5 on run 189, with no "unable to connect … lockdown" stall (runs 186 and 189
  had one). But push to TestFlight took **44.8 min against 31**: steps the change can't touch were about twice as
  slow (installing tools 6.1 min against 0.8, Release build check 7.5 against 3.1, ingestion runner 2.6 against
  1.3), on the same runner image, while the β job's own tool install on another Mac was normal (45 s). The likely
  reading is a slow host, not the change, but one run can't show it: a booted Simulator could also be taking
  CPU from everything else.
- **Next:** read the next two or three pushes' step times. If push to TestFlight isn't back near 31 minutes or
  below, propose undoing it; that's a pipeline change, so it waits for Nadav's yes.

## β waits for the checks (2026-12-14)

- **Asked:** on 2026-12-12 run 49014265844 uploaded a β build to TestFlight while its checks failed, because the
  `beta` job ran alongside them (the 2026-12-10 speed-up). The goal Nadav agreed to: "a build whose tests fail must
  never reach TestFlight". He approved it through the coding-factory dispatcher session, which sent it here.
- **What changed:** `beta` in `.github/workflows/pipeline.yml` now `needs: [checks, proxy]`, like Production's
  `deploy`. Nothing else in the workflow changed (triggers, path filters, cancellation, env, signing, steps).
  RELEASE_PROCESS (picture and job table), DECISIONS and ROADMAP say the same. Written by the session (config, as
  on 2026-12-10); Codex reviewed the plan and the change. Five of its six findings were wording in the docs and are
  fixed.
- **Proved on run 189** (`b700acf`, attempt 1, the push of this change): Claude proxy passed at 22:02:41 UTC, Lint
  & test passed at 22:26:01, and Deploy Staging started at 22:26:37, after both. Its "Archive and upload to
  TestFlight" step succeeded. In the old setup `beta` started with the checks.
- **Cost:** push to TestFlight took about 31 minutes on run 189 (22:02 to 22:33), against about 7 before. Booting
  the simulator in its own step (open item 3) is the next way to win some of it back.
- **Not verified:**
  - A run whose checks fail, with `beta` skipped: not seen live. It follows from GitHub's `needs` (a job whose
    needs fail is skipped), which Codex also confirmed against GitHub's documentation.
  - `gh run rerun <id> --failed` running `beta` after a re-run check passes: from GitHub's documentation, not seen.
- **Left out on purpose:** Codex asked for an automated test that `beta` keeps its `needs`. The repo has no tests
  of its workflow files, and one would only restate one line of config; the comment above `beta` says why the
  line is there. Nadav can ask for one.

## A back photo counts in outfits (2026-12-16)

- **Asked:** the dispatcher relayed it as a plan-only task; Nadav saw the plan and said "Build without button" (no
  "Read N backs": he has no back photos yet), with the recommended choices for the rest. Supersedes DECISIONS
  "2026-12-14: A back photo is only shown"; the new entry has the rules.
- **Who did what:** plan drafted on Fable, reviewed by Codex (all nine points taken). Built by the fitme-builder
  on Fable in three rounds. Reviews: mine, Codex twice and a separate Fable reviewer. The main finding, from all
  three: the first version could send the wearer or the room. Fixed: a person anywhere in the photo, a face in
  what would be sent, or a cutout over 85% of the frame means nothing is sent.
- **Where:** engine `BackView.swift` (pictures from behind, worst one decides), `DressCode.swift`
  (`isLeftOutForItsBack`), `Finishing.swift`, `PurchaseCheck.swift`, `Item.backLook`; app `BackPhotoReader`,
  `BackTagging.swift`, `ImagePipeline+Back.swift`, `BackLookRows.swift`, `BackPhotoEditor`, `ItemRecord` (five
  new optional fields), `TripPlanner.repeatedPiece`.
- **Checked:** `make lint test` (engine 778, proxy 269, app tests, both replays) and `make verify-release`, run by
  me after the last round. The no-back-look baselines were re-recorded on 3aa08c8 and match byte for byte.
  Simulator (screenshot mode, stub reader, demo navy tee with a flat-lay back photo): the new picker text, the
  reading landing as Graphic + statement with the front's rows unchanged, an owner choice with "Use the photo's
  reading" and back, and Remove clearing the photo and the back rows.
- **Not verified:**
  - Vision's real person and face checks on a real back photo: the Simulator stage uses detectors that always
    answer "nobody", and the tests inject answers. Needs a phone: a worn back photo should stay "not read", a
    flat lay should be read.
  - A real Claude reading of a back (the cost per read isn't measured either).
  - On screen: "Back not read yet" with its reasons, an extra's back photo (old picker text, no rows), and the trip
    note naming trousers.
- **Left as they are (older than this change):** AI turned off while a request is being signed can still let that
  one request through (all Claude calls); the layered pair cap runs before the extras budget.

## Next steps, in order

0. **1.0.2 to the App Store, when Nadav asks:** 1.0.1 is tagged and its build uploaded, but held: he doesn't
   submit it. 1.0.2 carries 1.0.1's changes, the note that says why a studio photo failed, the lost-drawing work
   and the bug fixes he sends. Before it: rewrite "What's New" in the listing file for 1.0.2, and he adds the
   "Other Diagnostic Data" row in App Privacy. Until Apple approves it, the App Store has 1.0.

0. **Studio photos:** round 3 (necklines, stored colors, lamp casts), a Simulator pass, the production proxy deploy
   with Nadav's go-ahead; then Nadav tries it on FitMe β with his iPhone (Vision): light pieces, dark pieces, a shirt, shoes.
   Look for holes, gray specks at the edges, and a neckline or collar drawn differently. The production proxy is
   deployed with his Google key; the first studio photo from the next release is the check that Google takes it.

0. **The face check:** Nadav adds a few worn photos on FitMe β (himself in a mirror, a friend wearing a piece,
   people behind). A photo with a face near the piece should keep his own photo; one without should get its studio
   photo as before. The piece doesn't say why it got none yet (only close-ups do): worth adding if it confuses him.

0. **Changing the bag during a trip:** Nadav tries it on his next trip on FitMe β. Then, if he wants it, Edit trip
   during a trip (plan from the bag, keep the days already begun).

0. **Check before you buy:** Nadav tries it in a shop on FitMe β: are the verdicts believable, is the photo read
   right under shop light, and does "You have one like it" catch what he owns and nothing else.

0. **Decisions from Nadav:**
   - Nothing open from this round: the photos are in, "avoid" stays as it works (his answer is in STYLE_PLAN), and
     fit in Your style is being built from the plan there.

0. **The stylist chat, in this order:**
   - Nadav tries it again on FitMe β once the new build is in: can the keyboard be put down (drag, tap, Send),
     is the message field ever behind it, does an opinion on a photo come without outfits, and does it still
     assume what it can't see. Then the outfits, the tone, and how long an answer takes.
   - When an answer can't be read again, look at the log for why (categories `chat` and `claude`; Console on a
     phone shows them) and decide then whether the app should try once more by itself.
   - The production proxy goes out with the release that carries the chat, on Nadav's go-ahead.

0. **Try on FitMe β:**
   - Wear something, tap **Add a photo of you**, and take a mirror shot: does the camera feel right, and is the
     photo big enough on the card? Add photos to the Milan days you already wore.
   - Closet → Insights: open a piece and go back a few times; the page should stay put.
   - Open Settings → Your style: is "What you told FitMe" clear now, and are the colors, the styles list and the
     fit choice each obvious at a glance?
   - Look at the new icon on your home screen, in light, dark and tinted (long-press the home screen → Edit →
     Customize).
   - Delete and reinstall to see onboarding ask for taste; then judge Today's order with two or three colors loved
     and one avoided.
   - Photograph a watch and a chain or ring: does the cut-out keep them, and are the category, metal and dress
     code right? Then judge the picks on Today and in a trip.
   - Photograph a bag, a belt, a hat and a scarf and check the category and warmth the tagger gives them.
   - Open a few of your own pieces and set their Fit; see whether new photos get a fit other than Regular.

0. **Try Find online on real items** on the phone with the API key: J.Crew, Uniqlo, Levi's and COS especially, and
   judge the re-tags.

1. **Confirm CI is green** and TestFlight got the build (`gh run list --limit 3`).
2. **Nadav tries trips and insights on FitMe β:**
   - load the demo closet, plan a real upcoming trip, and judge the bag and the day plans
   - add the Claude API key and tap "Check my bag"; judge the suggestions
   - on Today, tap "Use my calendar"; check the hints for real events
   - react to a week of suggestions, then look at Settings → Your style → What FitMe learned
   - on the trip: wear from "Today in…", then do the debrief at home
3. **Fix what that finds.** Likely candidates:
   - the day planner's 8 occasion chips per day make long trips a long scroll; consider presets ("same as
     yesterday", "all casual")
   - per-day manual weather edits (today a failed fetch falls back to mild days with a warning)
   - the statement floral shirt still leads many casual and travel plans; it may need a gentler share of the plan
   - keyword coverage for calendar hints (titles that should map to an occasion but don't)
4. **Try the batch camera on the phone:** Closet → + → Take photos, shoot 5–10 items, Done, check they land in the inbox
   and process. Check the permission prompt, the shutter feel, and that HEIC photos cut out well.
5. **Phase 5** ([ROADMAP.md](ROADMAP.md#phase-5-virtual-try-on-optional)): evaluate virtual try-on, only if wanted.
