# Every command CI runs is a target here, so "green locally" means "green in CI".
# Run `make help` for the list.

SHELL := /bin/bash
# macOS ships GNU Make 3.81, which ignores .SHELLFLAGS, so piped recipes set pipefail themselves.
PIPEFAIL := set -o pipefail;

PROJECT    := FitMe.xcodeproj
SCHEME     := FitMe
DERIVED    := DerivedData
# Newest available iPhone simulator; override with `make test SIMULATOR="iPhone 17 Pro"`.
SIMULATOR  ?= $(shell xcrun simctl list devices available | grep -oE 'iPhone [0-9]+( Pro)?( Max)?' | sort -V | tail -1)
DESTINATION = platform=iOS Simulator,name=$(SIMULATOR)
# CI turns it off with COVERAGE=NO: nothing there reads the coverage, and collecting it slows the app tests.
COVERAGE   ?= YES
XCODEBUILD := xcodebuild -project $(PROJECT) -derivedDataPath "$(DERIVED)"

.PHONY: help bootstrap project open format lint test test-engine test-app test-proxy build-runner ingestion-run \
	build-tryon-runner tryon-run build-replay test-replay closet-replay verify-release screenshots icons release usage clean print-simulator

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-16s %s\n", $$1, $$2}'

bootstrap: ## Install tools from the Brewfile and generate the Xcode project
	brew bundle --file=Brewfile
	$(MAKE) project

project: ## Generate FitMe.xcodeproj from project.yml
	xcodegen generate --quiet

open: project ## Generate and open the project in Xcode
	open $(PROJECT)

format: ## Format all Swift code in place
	swiftformat .

lint: ## Check formatting and lint (what CI runs)
	swiftformat --lint .
	swiftlint lint --strict --quiet

test: test-engine test-proxy test-app build-runner build-tryon-runner test-replay ## Run all tests, and build the Mac tools

test-engine: ## FitEngine package tests (fast, no simulator)
	cd Packages/FitEngine && swift test

test-proxy: ## Claude proxy (server/claude-proxy): typecheck and tests, no Cloudflare account needed
	cd server/claude-proxy && npm ci --no-audit --no-fund && npm run typecheck && npm test

TEST_TIME_ALLOWANCE := 120

# A stuck test (an await on a gate nobody opens, say) once held xcodebuild for 18 minutes and more. With the
# allowance, xcodebuild stops a test that runs over it, reports "Time limit was exceeded", fails the run and goes on
# with the remaining tests in a new process. Tried with Xcode 27.2: it applies to Swift Testing too, and ends waits
# that ignore cancellation, which a `.timeLimit` trait can't. Two minutes is far more than any app test needs.
test-app: project ## App tests on the iOS Simulator
	$(PIPEFAIL) $(XCODEBUILD) -scheme $(SCHEME) -destination '$(DESTINATION)' -enableCodeCoverage $(COVERAGE) \
		-test-timeouts-enabled YES -default-test-execution-time-allowance $(TEST_TIME_ALLOWANCE) test | xcbeautify

print-simulator: ## The simulator `make test-app` picks (CI boots it early)
	@echo "$(SIMULATOR)"

RUNNER := $(DERIVED)/Build/Products/Release/IngestionRunner

build-runner: project ## Build the ingestion runner (macOS), so a change to the app's pipeline can't break it unseen
	$(PIPEFAIL) $(XCODEBUILD) -scheme IngestionRunner -configuration Release -destination 'platform=macOS' build \
		| xcbeautify

# Photos and output stay outside the checkout; the runner refuses an OUT inside it.
ingestion-run: build-runner ## The app's photo pipeline on a folder: PHOTOS=<dir> OUT=<dir> ARGS="--live" or ARGS="--replay <earlier OUT>"
	@test -n "$(PHOTOS)" -o -n "$(findstring --replay,$(ARGS))" || { echo "PHOTOS=<folder> is required"; exit 1; }
	@test -n "$(OUT)" || { echo "OUT=<folder> is required"; exit 1; }
	"$(RUNNER)" $(if $(PHOTOS),--photos "$(PHOTOS)") --out "$(OUT)" $(ARGS)

TRYON_RUNNER := $(DERIVED)/Build/Products/Release/TryOnRunner

build-tryon-runner: project ## Build the try-on runner (macOS), so a change to the app's try-on code can't break it unseen
	$(PIPEFAIL) $(XCODEBUILD) -scheme TryOnRunner -configuration Release -destination 'platform=macOS' build \
		| xcbeautify

# The set file, its photos and the output stay outside every checkout; the runner refuses otherwise.
tryon-run: build-tryon-runner ## Try-ons on staging: SET=<set.json> OUT=<dir>; a dry run unless ARGS="--live --max <n>"
	@test -n "$(SET)" || { echo "SET=<set.json> is required"; exit 1; }
	@test -n "$(OUT)" || { echo "OUT=<folder> is required"; exit 1; }
	"$(TRYON_RUNNER)" --set "$(SET)" --out "$(OUT)" $(ARGS)

REPLAY := $(DERIVED)/Build/Products/Release/ClosetReplay

build-replay: project ## Build the closet replay (macOS)
	$(PIPEFAIL) $(XCODEBUILD) -scheme ClosetReplay -configuration Release -destination 'platform=macOS' build \
		| xcbeautify

test-replay: build-replay ## Export and replay the demo and women's test closets; fails on findings nothing explains
	"$(REPLAY)" --check

# The report names the closet's pieces; the replay refuses an OUT inside any git checkout.
closet-replay: build-replay ## The engine's grid on an exported closet: FILE=<.fitmecloset> OUT=<folder outside the repo>
	@test -n "$(FILE)" || { echo "FILE=<closet file> is required"; exit 1; }
	@test -n "$(OUT)" || { echo "OUT=<folder> is required"; exit 1; }
	@"$(REPLAY)" --file "$(FILE)" --out "$(OUT)"

verify-release: project ## Build Release and fail if any demo data made it into the app
	$(PIPEFAIL) $(XCODEBUILD) -scheme $(SCHEME) -configuration Release -destination 'generic/platform=iOS Simulator' \
		build CODE_SIGNING_ALLOWED=NO | xcbeautify
	scripts/verify-release.sh "$(DERIVED)/Build/Products/Release-iphonesimulator/FitMe.app"

screenshots: project ## App Store screenshots (6.3- and 6.9-inch iPhone) into docs/store/screenshots
	scripts/screenshots.sh

icons: ## Re-render app icons
	swift scripts/make-app-icons.swift

release: ## Ship to production: make release VERSION=1.2.0
	scripts/release.sh "$(VERSION)"

ENV ?= production

usage: ## The proxy's daily usage totals and an estimated cost: make usage ENV=staging|production (signed-in wrangler)
	node scripts/usage.mjs --env "$(ENV)"

clean: ## Remove build output and the generated project
	rm -rf $(DERIVED) $(PROJECT) Packages/FitEngine/.build
