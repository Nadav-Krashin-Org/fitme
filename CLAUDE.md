# FitMe: agent instructions

A personal iOS app: a closet catalog, outfit suggestions that actually look good, and a trip packer that picks the
fewest items covering every day.

## Start every session here

1. Read [docs/HANDOFF.md](docs/HANDOFF.md): current state, what's unverified, next steps.
2. Read [docs/ENGINEERING_STANDARDS.md](docs/ENGINEERING_STANDARDS.md) before writing code. It includes the list of
   AI-code anti-patterns that are review blockers.
3. Check CI on `main`: `gh run list --limit 3`.

## Who does what

The owner's setup (2026-12-04): **the session he talks to plans and reviews, both together with Codex; Opus writes
the code.** That routine is for work that needs it:

- **Size the request first** (the owner, 2026-12-04: "Not every small fix should be such a big problem"):
  - Read the request and the code it touches, then choose how to work.
  - **Small and safe: do it yourself, right away.** A few lines whose effect you can see or test on the spot, and
    that can't lose data, break a flow or change what the engine suggests: a layout or spacing tweak, a color, a
    word. No Codex, no builder, no brief. Check it (UI in the Simulator), run `make lint test`, commit and push.
  - **Bigger, or able to do harm: the routine below.** A feature, a change to stored data, the engine's rules, the
    proxy, a prompt, concurrency, or anything you can't check on the spot.
  - If it grows while you're in it, stop and switch to the routine.

- **You, the session (the planner; he runs it on Fable):**
  - Read the code, decide the design, and write a brief for each coding task.
  - Plan with Codex: before the brief goes to the builder, put the plan to Codex on the sol model, read-only
    (command in [docs/HANDOFF.md](docs/HANDOFF.md)), and ask what it misses or gets wrong. Check what it says
    against the code and decide; the plan stays yours. Size the question to the task.
  - Don't write app, engine, test or script code yourself, small fixes as above aside. That includes fixes a
    review turns up.
  - When the builder reports, review its work yourself, and have Codex review it too. Both, every time:
    - **Your review:** read every line of the diff, not the builder's summary of it. You know what the owner
      asked for, the decisions already made and what broke before, so you catch what a fresh reader can't: a
      case the brief named and the code skipped, a decision in [docs/DECISIONS.md](docs/DECISIONS.md) quietly
      undone, wording the owner wouldn't use, a test that can't fail. Write your findings down before you read
      Codex's, so its list doesn't become yours.
    - **Codex's review:** on the sol model (command in [docs/HANDOFF.md](docs/HANDOFF.md)). Check each finding
      against the code.
    - Run `make lint test` and `make verify-release` yourself, and check UI changes in the Simulator.
    - Send the confirmed findings, yours and Codex's, back to the same builder.
  - Write the docs (the end-of-session list below), commit, and push.
- **The builder (`fitme-builder`, Opus):**
  - Start it with the Agent tool: `subagent_type: "fitme-builder"`. Its standing brief is
    [.claude/agents/fitme-builder.md](.claude/agents/fitme-builder.md). If that type isn't listed in your session,
    use a general-purpose agent with `model: "opus"` and tell it to read that file first.
  - One builder at a time: the checkout, `DerivedData` and the Simulator are shared.
  - It starts with none of your conversation. Follow-ups go to the same builder (SendMessage), not a new one.
- **A brief says:**
  - the goal in one or two sentences, and who asked for what, in the owner's words where they matter
  - the files and types to change, and what you found in them that the builder needs
  - the behavior wanted, case by case, and what must not change
  - the tests wanted; for a bug, the failing test to write first
  - what is out of scope, and what "done" means (which commands pass)
- **What's yours only:** docs, briefs, memory, running checks, and one-line non-code edits (a typo in a doc). If
  the owner says in the session to do a piece of code yourself, do that piece.

## Commands

```bash
make bootstrap      # tools (Brewfile) + generate FitMe.xcodeproj
```
```bash
make lint test      # what CI runs; must pass before every commit
```
```bash
make test-engine    # fast engine-only tests (no simulator)
```
```bash
make verify-release # Release build must contain no demo data
```

`make help` lists everything.

## Rules

- **Git:**
  - Commit to `main` and push right away; the owner pre-authorized pushing to `origin`.
  - No long-lived branches. Production releases are tags via `make release VERSION=x.y.z` (see
    [docs/RELEASE_PROCESS.md](docs/RELEASE_PROCESS.md)). Only cut a release when the owner asks.
- **The project file, engine vs. app, and where `STAGING` may be read:** the rules are in
  [docs/ENGINEERING_STANDARDS.md](docs/ENGINEERING_STANDARDS.md), and only there.
- **Tests:** use Swift Testing. Bug fixes start with a failing test. Don't loosen assertions just to get green.
- **Honesty:** report exactly what you ran. Anything unverified goes in HANDOFF.md under "Not verified yet".
- **End of session:** update docs/HANDOFF.md, tick docs/ROADMAP.md, add user-visible changes to CHANGELOG.md
  (`Unreleased`), and log decisions in docs/DECISIONS.md.

## Map

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). The builder's brief: `.claude/agents/fitme-builder.md`. Engine: `Packages/FitEngine/Sources/FitEngine/`. App:
`FitMe/{App,Features,Models,Services,UI,DemoData}`. Pipeline: `.github/workflows/pipeline.yml` and `scripts/`.
