# Branching, environments and CI/CD

## In one picture

```
 work ──► commit on main ──► push ──► CI: format · lint · engine tests · app tests   (about 8 minutes)
                                       │    and the proxy's tests, only if all pass
                                       ▼
                                    Deploy STAGING ──► TestFlight: "FitMe β"           (about 7 minutes more)
                                          │                (demo closet available)
                                          │ happy with it on your phone?
                                          ▼
               make release VERSION=1.2.0  (tags v1.2.0 on main, pushes the tag)
                                          │
                                          ▼
                 CI again ──► approval gate ──► Deploy PRODUCTION ──► TestFlight: "FitMe"
                                                                        (then optional App Store release)
```

## Git strategy: trunk-based, one branch

- **`main` is the only long-lived branch.** It must always build and pass tests, and every push to it that changes more than
  notes ships to Staging once its checks pass.
- **Small changes** are committed straight to `main` after `make test` passes locally.
- **Bigger or risky changes** use a short-lived branch (`feat/<topic>`, `fix/<topic>`) and a pull request:
  - CI runs on the PR.
  - Squash-merge, then delete the branch.
  - Branches never live longer than the work they hold.
- **Production releases are tags, not branches.**
  - `vMAJOR.MINOR.PATCH` (e.g. `v0.3.0`) on a commit that has already been on Staging.
  - Fixing a release means a new commit on `main` and a new tag. There are no release branches.

## Environments

| | Staging | Production |
|---|---|---|
| Trigger | every push to `main` | a `v*` tag |
| Build configuration | `Staging` | `Release` |
| Bundle ID | `io.github.nadavkrashin.fitme.staging` | `io.github.nadavkrashin.fitme` |
| Home-screen name | FitMe β | FitMe |
| Demo closet | compiled in: "Load demo closet" in Settings | **not compiled in** (verified in CI) |
| Data | its own app container: separate closet, Keychain and API key | your real closet |
| Distribution | TestFlight (internal testers) | TestFlight, then App Store release when wanted |
| Approval | automatic | manual approval on the GitHub `production` environment |

Because the bundle IDs differ, **both apps install side by side** on your iPhone and never share data. Experiment
with demo fits in FitMe β while your real closet stays in FitMe.

Local runs from Xcode use the **`Debug`** configuration, which behaves like Staging (staging bundle ID, demo closet
available) and adds debug tooling.

How it's wired:
- `project.yml` defines the three configurations, each with its own bundle ID, display name and
  `SWIFT_ACTIVE_COMPILATION_CONDITIONS` (`DEBUG STAGING`, `STAGING`, none).
- `AppEnvironment.swift` is the only place that reads those conditions.
- The demo closet resource is excluded from `Release` via `EXCLUDED_SOURCE_FILE_NAMES`.

## Versioning

- **Marketing version** (`CFBundleShortVersionString`): `MARKETING_VERSION` in `project.yml`. `make release` sets it
  to the tag's version.
- **Build number** (`CFBundleVersion`): the GitHub Actions run number, set by CI. It's unique and always
  increasing, as TestFlight requires.
- [CHANGELOG.md](../CHANGELOG.md) gets an entry per release (`make release` won't run with an empty
  `Unreleased` section).

## CI/CD pipeline (`.github/workflows/pipeline.yml`)

| Job | Runs on | What it does |
|---|---|---|
| `checks` | every PR, every push to `main`, every tag (pushes to `main` on the Mac mini while `MAC_MINI_RUNNER=on`, below) | On tags, checks the tag matches `MARKETING_VERSION`. Boots the iOS Simulator early, best effort. Then runs `make lint`, `make test-engine`, `make test-app` (on that Simulator, coverage off: `COVERAGE=NO`) and `make verify-release` (a Release build must contain no demo data). On the Mac mini the engine and app tests run at the same time, in one step. |
| `proxy` | every PR, every push to `main`, every tag | Typechecks and tests the Claude proxy (`server/claude-proxy`). It doesn't deploy it: that is done by hand. |
| `beta` | pushes to `main`, after `checks` and `proxy` | Uploads the Staging build to TestFlight (`staging` environment), only once both jobs have passed on the same commit (since 2026-12-14; before that it ran alongside them, and on 2026-12-12 a build whose tests failed reached TestFlight). If either fails, `beta` is skipped, and re-running the failed job with `gh run rerun <id> --failed` runs `beta` after it. A run cancelled by a newer push uploads nothing; the newer push's run does. A β build is out about 5 to 7 minutes after the checks end. It installs only xcodegen (and xcbeautify, if the Mac lacks it), not the Brewfile. |
| `deploy` | `v*` tags, after `checks` and `proxy` | Uses the `production` environment, which waits for **manual approval**. Runs `scripts/deploy.sh`, which archives, re-checks Release for demo data, and uploads to TestFlight. |

What starts a run, and what stops one (2026-12-10):
- A push that changes only `docs/**`, `.md` files, `site/**` or `marketing/**` starts **no run** (the site has `pages.yml`). Tags
  always run. If `make release` is given a version already stamped in `project.yml`, its commit changes only the
  changelog: the tag's Production run still happens, the `main` run and its β build don't.
- A newer push to `main` **cancels** the run before it. A tag's run is never cancelled.
- A β upload cancelled midway may still appear in TestFlight; the next push's build has a higher build number.
- When GitHub drops a job ("not acquired by Runner"), push again or start a fresh run; don't re-run the failed job
  of the Pages workflow (it then finds two artifacts).

The Mac mini runner (since 2026-12-16):
- With the repo variable `MAC_MINI_RUNNER` set to `on`, `checks` runs on Nadav's Mac mini for **pushes to `main`
  only** (runner `mac-mini-fitme`, label `fitme-mini`, org `Nadav-Krashin-Org`). Pull requests, tags, runs started
  by hand, `proxy`, `beta` and `deploy` stay on GitHub's machines; signing and App Store Connect secrets never
  reach the Mac. The org's runner group serves only `pipeline.yml` on `main`, so anything else routed there would
  wait in the queue.
- The runner is the standard user `ci-runner`, started at boot by
  `/Library/LaunchDaemons/actions.runner.Nadav-Krashin-Org.mac-mini-fitme.plist` (nobody logs in to that account;
  logging in to it and switching back froze the screen twice). It can't use sudo, can't read `/Users/atlas`, and
  installs nothing: Xcode (`/Applications/Xcode-27.2.0.app`) and the tools are installed by an admin, and the
  job fails naming what's missing. Each run makes its own Simulator and deletes it, and removes the build folders.
- A Mac run takes about 8 minutes against 45 on GitHub's Macs (2026-12-16, same checks).
- **The app tests' build folder stays between runs** (since 2026-12-17), outside the checkout, in ci-runner's
  `~/Library/Caches/FitMe-CI/DerivedData-<Xcode build>-<xcodegen version>-g<generation>`. A new Xcode or xcodegen
  starts a fresh one and the old is deleted. Each run deletes its test result bundles, and the folder if it's over
  15 GB. `verify-release` and the Mac tools still build in the checkout, fresh every run. **If a run fails from stale
  build state:** bump `CACHE_GENERATION` in the `checks` job in a commit. If the folder can't be written, the app
  tests build in the checkout, with a warning.
- **Turning it off** (the Mac is away, broken or being updated): `gh variable delete MAC_MINI_RUNNER`, cancel any
  run waiting for the Mac (`gh run cancel <id>`), then push again; new runs go to GitHub. Whether re-running a
  cancelled job picks up the change isn't known: push instead. A job waiting for an offline Mac waits up to 24 h.
- **Updating Xcode on the Mac:** change the path in the "Use the Mac's Xcode and tools" step in the same commit.
- **The runner itself:** official GitHub runner, updates itself. To remove it: as an admin,
  `sudo launchctl bootout system /Library/LaunchDaemons/actions.runner.Nadav-Krashin-Org.mac-mini-fitme.plist`, then
  remove it in the org's Settings → Actions → Runners.

Signing:
- Deploy jobs use Xcode **cloud-managed signing** with an App Store Connect API key (`-allowProvisioningUpdates`
  plus `-authenticationKey*` flags).
- There are no certificates or provisioning profiles in the repo or CI secrets, and no fastlane.
- If the API key secrets aren't set yet, the deploy jobs skip with a notice instead of failing.

Public repo: GitHub-hosted macOS runners are free for public repositories.

## One-time setup (owner: Nadav)

**Status as of 2026-11-06:** everything is done except the TestFlight testers.
- Team `4ARX779852` ("Nadav Krashin", Individual).
- iPhone 16 Pro registered.
- App Store Connect records:
  - **FitForMe** (production; "FitMe" was taken as an App Store name, and the home screen still shows "FitMe")
  - **FitMe Staging**
- The `production` environment requires Nadav's approval and only accepts `v*` tags.
- API key "FitMe CI" (Admin).
- A Program License Agreement update had to be accepted first. Apple blocks all signing until the account holder
  accepts new agreements, so if signing suddenly fails, check developer.apple.com for a banner.

These steps need your Apple and GitHub accounts, so an agent can't do them. Tick them off here as they're done.

- [x] **Sign in to Xcode** with your Apple ID (Xcode → Settings → Accounts). Put your **Team ID** (10 characters,
  shown in the Apple Developer portal under Membership) into `project.yml` → `settings.base.DEVELOPMENT_TEAM`, or
  give it to the agent.
- [x] **Create two app records** in [App Store Connect](https://appstoreconnect.apple.com) → Apps → "+":
  - "FitMe" with bundle ID `io.github.nadavkrashin.fitme`.
  - "FitMe Staging" with bundle ID `io.github.nadavkrashin.fitme.staging`.
  - If the bundle IDs aren't offered, register them first under Certificates, IDs & Profiles → Identifiers.
- [x] **Create an App Store Connect API key:** Users and Access → Integrations → App Store Connect API → "+". Role:
  **Admin** (cloud signing needs it). Download the `.p8` file; you can only download it once.
- [x] **Create the GitHub environments _before_ adding secrets** (repo → Settings → Environments):
  - `production`, with yourself as **required reviewer**.
  - `staging`, with no rules.

  If you skip this, the first tag push creates `production` without the approval gate.
- [x] **Add GitHub secrets and variables** (repo → Settings → Secrets and variables → Actions), or run the commands
  below:
  ```bash
  gh secret set ASC_KEY_ID --body "<key id>"
  ```
  ```bash
  gh secret set ASC_ISSUER_ID --body "<issuer id>"
  ```
  ```bash
  gh secret set ASC_PRIVATE_KEY < AuthKey_XXXX.p8
  ```
  ```bash
  gh variable set APPLE_TEAM_ID --body "<team id>"
  ```
- [ ] **TestFlight:** in each app's TestFlight tab, add yourself to an internal testing group, then install
  TestFlight on your iPhone.

## Everyday commands

```bash
make bootstrap    # install tools (Brewfile) and generate the Xcode project
```
```bash
make test         # everything CI runs, locally
```
```bash
make release VERSION=0.2.0   # bump version, tag v0.2.0, push → production pipeline
```

Full list: `make help`.

## Rolling back

- **Staging:** push a fix or `git revert` to `main`. The next build replaces the old one.
- **Production:** TestFlight builds stay available, so you can reinstall the previous build from the TestFlight
  app right away. Then fix on `main` and release a new patch tag. Never move or delete a published tag.

## Claude proxy (one-time, Nadav)

The proxy (`server/claude-proxy`) holds the Anthropic key; the app never has it. It's tested in CI but deploys by
hand, because it needs your Cloudflare account.

1. Create a free Cloudflare account. Durable Objects on SQLite are available on the free plan.
2. In the Anthropic Console, create an API key for FitMe production and set a monthly spend limit.
3. From `server/claude-proxy`:
   ```bash
   npx wrangler login
   ```
   ```bash
   npx wrangler secret put ANTHROPIC_API_KEY --env staging
   ```
   ```bash
   npx wrangler secret put CHALLENGE_SECRET --env staging
   ```
   ```bash
   npm run deploy:staging
   ```
   Then the same three commands with `--env production` / `deploy:production`. `CHALLENGE_SECRET` is any long
   random string (for example `openssl rand -hex 32`), different per environment.
4. Give the agent the two `workers.dev` URLs wrangler prints. It sets `FITME_PROXY_URL` per configuration in
   `project.yml` and adds the App Attest entitlement (`com.apple.developer.devicecheck.appattest-environment`); if
   cloud signing then complains, enable the App Attest capability for both bundle IDs in the developer portal.

Tuning without a release: allowances, the daily token cap and the kill switch (`AI_PAUSED = "true"`) are
`[env.*.vars]` in `wrangler.toml`; change them and redeploy the Worker.

**Required: the proxy goes first.** Deploy the proxy to an environment before an app build that depends on its new
behavior reaches that environment. The proxy refuses request fields it doesn't know, so an app ahead of its proxy
fails. Example: the studio check (2026-12-05) has the app send `check: true` with every studio photo; a production
proxy without the judge answers 400, and every studio photo would fail. So `npm run deploy:production` comes before
the release that carries it.
