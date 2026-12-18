# Handoff

**Read this first.** Where things stand, what isn't verified, and what's next. Whoever ends a work session (person
or agent) updates it before the final commit. Keep it short: when a piece of work is finished, move its notes to
this month's file in [history/](history/) and leave a line here only while something about it is still open.

_Last updated: 2026-12-18._

- **History:** everything this file used to hold, by month, is in [history/](history/) (find a topic by its dated
  heading). Decisions are in [DECISIONS.md](DECISIONS.md), with an index at the top.
- **Rules for code:** [ENGINEERING_STANDARDS.md](ENGINEERING_STANDARDS.md). **Who does what:** [CLAUDE.md](../CLAUDE.md).

## What is live

- **FitForMe 1.0.2 is in the App Store** (https://apps.apple.com/app/id6831442093), released 2026-12-11, tag
  `v1.0.2` (`bd0602a`). Only cut a release when Nadav asks.
- **FitMe β** (the Staging build) goes to TestFlight on every push to `main` that starts a run, once the checks and
  the proxy's tests pass. Pushes that only touch `docs/**`, `.md`, `site/**` or `marketing/**` start no run; a newer
  push cancels an older run before it uploads. The newest: build 218 (`e7d2c93`, the CI speed-ups; the app is the same as
  build 217, brief 6), uploaded 2026-12-17 (run #218: checks, proxy and Deploy Staging all passed).
- **CI:** the repo is `Nadav-Krashin-Org/fitme` (public). Lint & test runs on the Mac mini's self-hosted runner
  (user `ci-runner`), about 7.5 minutes; the deploy jobs still run on GitHub's `xcode-27` Macs. Since `e7d2c93`
  (2026-12-17) the engine and app tests run side by side there, the app tests' Debug build folder is kept between
  runs (reset: bump `CACHE_GENERATION`), coverage is off in CI, and the deploy jobs install only xcodegen (and
  xcbeautify if missing). Details: RELEASE_PROCESS.md, "The Mac mini runner".
- **The proxy** (`server/claude-proxy`, a Cloudflare Worker) is deployed by hand, never by CI.
  - Staging: https://fitme-claude-proxy-staging.krashin23.workers.dev, version `7975b106` (main at 639f258: `/v1/usage`), **try-on ON**.
    Deploy it with `npx wrangler deploy --env staging --var TRYON_ENABLED:true` to keep try-on on: a plain
    `npm run deploy:staging` turns it off. Check with `curl -X POST …/v1/tryon`: 400 means on, 404 off.
  - Production: https://fitme-claude-proxy.krashin23.workers.dev, version `95aaebc1` (fit and `/v1/usage`, main at 639f258;
    deployed 2026-12-18 on Nadav's "Deploy" of 2026-12-17), try-on off. A production deploy needs Nadav's yes each time.
  - `make usage ENV=staging|production` prints totals. Live logs: `npx wrangler tail --env staging --format json`
    (no worker name: with `--env` the name gets "-staging" twice). Stop the tail when done.

## Virtual try-on ("See it on me"), FitMe β only

Built from [TRYON_PLAN.md](TRYON_PLAN.md): Google's Nano Banana 3 draws, Claude checks every picture first. 30 a
month per phone, 40 a day on staging. Decisions: DECISIONS.md, the 2026-12-16 and 2026-12-17 entries.

- **What a user sees now (`19e9907`):** "See it on me" pinned at the bottom of the outfit until there's a picture.
  The picture shows large, with the month's count bottom-left and "Try again" bottom-right. A piece drawn wrong or
  left out is shown with a line under it naming the piece (it counts). Someone else in the picture, or no try-on,
  is hidden with a card that says why; that one is given back (up to 10 a month). A hidden or unchecked try-on stays
  with the outfit on reopen, with no count. The photo of the user is added or changed only in Settings, under AI
  and privacy; the cards say so and offer Open Settings.
- **Staging stage:** `-FitMeScreenshots -FitMeTryOn picture|lastOne|pieceWrong|rejected|differentPerson|
  feetCutOff|noConnection|busyToday|noPhoto` (Staging only).
- **Known, accepted:** a reopen racing a save; a partial write after a disk error; an older build leaving a stale
  findings file; two screens of one outfit saving under different keys at once; a live refusal card after its
  inputs changed; a refusal while the phone is locked isn't kept; `x-fitme-remaining` can be one low when a shown and
  a refused try-on finish together; a refusal right after the month turns can say `counted: true`; a stale first doc
  line on `TryOnBar.showsButton(for:)`; nothing tests "at most two actions" on a failure; Open Settings opens the
  Settings tab, not Your photo itself.
- **Nadav decides before try-on leaves β:** the production deploy with `TRYON_ENABLED`; the App Store age rating;
  turning off Google AI Studio's data logging (on by default, keeps requests up to 55 days); billing on the Google
  project; the consent wording in `TryOnConsentView`.

## Not verified yet

- Batch 3 on a real try-on: how Nano Banana 3 draws the new fit lines and how the check judges them (only the
  six-picture fit test before the build was real). The studio advice for a piece already showing its studio photo
  was checked by tests only: the demo stage has no studio photo to show.
- Save to Photos on a real iPhone. Known and older than this batch: on reopening an outfit with a kept picture,
  "See it on me" can show for a moment before the picture is read (Codex, 2026-12-17, low).
- Brief 6 on Nadav's phone (the note line, a hidden try-on surviving a
  reopen).
- The try-on screens on a small iPhone; VoiceOver on the picture.
- The App Attest fix ("Apple couldn't verify this iPhone" on some rows of a batch): on `main` and in FitMe β since
  2026-12-12, not confirmed on a real iPhone (it can't be tried in the Simulator). See history/2026-12.md,
  "Apple couldn't verify this iPhone (2026-12-12)".
- On the Mac mini runner: that cancelling a run stops the background engine tests, and memory use with both test
  suites at once (run #218 passed; nothing was measured).
- Other `TodayModel` tests weren't audited for depending on today's date (one was fixed on 2026-12-17).
- Why the builder ran on Fable on 2026-12-17 although its definition says `model: opus`. Start it with
  `model: "opus"` to be sure.

## Next steps

1. **Queue (2026-12-17), in order:**
   - Batch 3 (fit sent with each try-on, the outfit screen following edits, studio advice) is in build 221. 221 was
     still processing at Apple at 16:20 UTC (219 and 220 took about 70 minutes). Production's proxy must be
     deployed (his yes) before any production build sends fit; today try-on is staging only.
   - Batch 3b, pictures from before fits keep showing: pushed as 5ff0717, CI passed, build 222.
   - Smooth Try again: pushed as 0f6d523 (DECISIONS, same day). Open question to Nadav: should a failed Try
     again keep the old picture with the failure under it, so nothing moves? Today the shorter card replaces it.
   - Swaps step 1 (no cap): pushed as a763614, build 224. Step 2, "Not for today" for clothes and shoes: pushed with
     this HANDOFF. A failed Try again keeps the old picture: pushed with this HANDOFF. Swaps step 3, extras: pushed with this HANDOFF. "See it on me" placement (Nadav picked option 2, on the
     occasion tag's row): pushed with this HANDOFF. Queue empty. The swaps, approved ("Just the swap plan", 2026-12-17): no cap of 8, every option that passes best first;
     a "Not for today" list of the left-out pieces with one reason each, tappable (a forced pick stays until Today
     rebuilds its list); a repeat of a card on screen shown but not tappable; extras' reasons in a later step.
     Not the small fixes batch. The brief is in the session's scratchpad (swaps-brief.md).
2. **Warmth under a warm coat, and the Dec 16 small fixes: build 230** (f6df023, 2026-12-18, "Send both"). See DECISIONS
   for both.
   **Effort warm-up by activity, and olive by name: build 231** (6cd7c5a, "Ok do both", 2026-12-18): see DECISIONS. Open, for Nadav:
   his saved olive camp-collar shirt still shows "Dark grey" (only new measurements are re-read; changing a saved
   piece needs his yes); a rainy 25° hike now leads without a rain shell; trips, packing and the stylist chat have
   no Run/Gym choice (a Sport day there is a run); the demo half-zip's photo is a darkened copy of the camel
   quarter-zip's (a real one would cost an image generation). Not tested: the Today notes line can show the other
   workout's gap note until the new search lands (as with a weather change).
   **Tab titles level with Today's: build 232** (54c8c06, Nadav, 2026-12-18): the other tabs had a standard large title, on a row of its
   own below the toolbar; every tab now uses `tabTitle(_:)` (`UI/Components.swift`), Today's inline large title.
   Checked on the iPhone 18 Pro Max only, at the top of each tab; not on a small iPhone or with large text.
3. **AI quotas in Settings: pushed** (2026-12-18, "Your AI this month"), with "No short over short". Staging proxy
   `7975b106` and production `95aaebc1` have `/v1/usage`. Nadav: the screen never reaches the proxy with AI not
   allowed ("Yes"), and yes to its production deploy ("Deploy"), with the month-boundary refund fix. Oversized
   wording: no change, the quarter zip came out right on 221+ ("It came out fine for now").
4. **CI speed, the warm run:** run 50073039934 (23bedd0) reused the build folder ("App tests build in
   …/DerivedData-27B52-2.49.1-g1", no warning), but "Engine and app tests" took 5.6 minutes against 5.2 cold: that
   push changed many app files. Checks 7.9 minutes, push to upload 13.2. Judge it again on a push that changes little.
5. **Brief 6 on his phone** (build 217 or 218).
6. **The ad** ([AD_PLAN.md](AD_PLAN.md)), last known 2026-12-12: his pick of music, a render at 1440x2560, a look on
   an iPhone in Reels and Stories, then budget and countries.
6. Confirm the App Attest fix on a real iPhone, then decide with him whether it goes out as 1.0.3.
7. Colors for worn pieces that have no studio photo, and shoes photographed from above.
8. Small: `StudioAttemptTests` line 229 uses `#require` where `#expect` would do; a stray `FitMe 2.xcodeproj` in the
   folder (untracked; ask before deleting); the EU trader status in App Store Connect is Nadav's.
9. Not in the notes cleanup, waiting on his yes: hooks (block `.xcodeproj` edits, swiftformat on edit) and a CI
   check that `STAGING` stays where it's allowed (a pipeline change).

## CI speed audit (2026-12-17; items 1 to 3 and R1 built in `e7d2c93`, see DECISIONS.md)

Medians from 9 runs on main on the Mac mini runner (49745447203 to 50026594768):
- Lint & test 8.6 min (was 43.8 on GitHub's Macs): app tests 3.7, engine tests 2.5 (one test,
  `PurchaseCheckTests.theSameAnswerEveryTime`, takes 69 to 82 s, the whole engine test run), lint 31 s, Release
  verify 59 s. Checkout, tools and the Simulator take seconds: everything installed is already reused.
- Deploy Staging (still on GitHub's Macs) 7.1 min, sometimes after a 5 to 10 min wait for a free Mac. Push to
  TestFlight about 16.5 min.

Proposals (savings estimated); Nadav picked 1 to 3 and R1:
1. Run engine and app tests at the same time: about 2 min. Risk: memory contention on 16 GB.
2. Keep Debug build output between runs, outside the checkout: about 1 min. Risk: stale state. `verify-release`
   keeps a fresh folder.
3. Turn code coverage off in CI (nothing reads it): 10 to 30 s.
4. Find why that one engine test is slow: a code change, through the builder.
- R1 (release pipeline, needs his yes): deploy jobs install only xcodegen, not the whole Brewfile: about 0.5 min.
- R2 (release pipeline, needs his yes): Deploy Staging on the Mac mini: 3 to 4 min plus no queue. Risk: the App Store
  Connect key and signing on a Mac also used for development.
Not worth it: tool installs, npm, SPM, keeping a Simulator booted. Not verified: whether ci-runner's own caches
persist (its home folder wasn't readable).

## What Nadav has asked of a session (beyond CLAUDE.md)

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
- **Pacing (2026-12-16).** His words: "After each batch reaches main, go straight to the next one without waiting for
  me. Stop only for his yes on re-tagging existing items, release pipeline changes or anything that costs money."
- **A Simulator check over saving time (2026-12-16).** His words: "I prefer having a simulator check when its needed
  to verify quality instead of saving time".
- **Never tap through the AI consent screen, and never tap "Allow try-on"** in the Simulator: consent is his. If a
  test run resets the app and the consent screen appears, wait for the tests, reinstall and relaunch.
- **No real Google or Claude calls** in CI or the normal test suites. Real try-ons cost money: his yes first.
- **His closet stays out of the repo.** His closet export lives outside it; no names taken from his closet in
  committed files; the builder doesn't read his closet.
- **Never `git commit -a` while a builder works:** stage by path.
- **Fable's limit:** his Fable quota ran out on 2026-12-17 and resets 2026-12-20 at 19:00 Israel time. Until then,
  reviews that would use Fable use an Opus reviewer.

## Codex: commands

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

## Things that cost time, so the next session does not pay again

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
