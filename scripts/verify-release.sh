#!/usr/bin/env bash
# Fails if a production app bundle contains staging-only demo data, a test closet or closet import code.
# Usage: scripts/verify-release.sh path/to/FitMe.app
set -euo pipefail

app="${1:?usage: verify-release.sh path/to/FitMe.app}"
[[ -d "$app" ]] || { echo "No app bundle at $app" >&2; exit 1; }

if find "$app" \( -name 'DemoCloset*' -o -name 'demo-*.png' \) | grep -q .; then
    echo "error: demo closet resource found in Release bundle" >&2
    exit 1
fi
# The engine tests' women's closet is read by the closet replay from the checkout; it is no resource of the app.
if find "$app" -name 'womens-closet*' | grep -q .; then
    echo "error: engine test closet found in Release bundle" >&2
    exit 1
fi
binary="$app/FitMe"
[[ -f "$binary" ]] || { echo "No binary at $binary" >&2; exit 1; }
# grep -c reads all input (grep -q would SIGPIPE strings); "|| true" only covers "zero matches".
matches="$(strings "$binary" | grep -c 'DemoCloset' || true)"
if [[ "$matches" != "0" ]]; then
    echo "error: demo closet code found in Release binary ($matches references)" >&2
    exit 1
fi
# Importing a closet file is FitMe β's only (DemoData/ClosetImport*): a Release binary must not be able to replace its
# store.
matches="$(strings "$binary" | grep -c 'ClosetImport' || true)"
if [[ "$matches" != "0" ]]; then
    echo "error: closet import code found in Release binary ($matches references)" >&2
    exit 1
fi
# The canned try-on is the screenshot stage's (DemoData/ScreenshotTryOn): a Release binary only ever asks the proxy.
matches="$(strings "$binary" | grep -c 'ScreenshotTryOn' || true)"
if [[ "$matches" != "0" ]]; then
    echo "error: the screenshot stage's try-on found in Release binary ($matches references)" >&2
    exit 1
fi
# "Not for today" on show (DemoData/ScreenshotSwapReasons, `-FitMeSwapReasons`): the stage's laundry and turned-down
# outfit are never a Release binary's.
for marker in ScreenshotSwapReasons FitMeSwapReasons; do
    matches="$(strings "$binary" | grep -c "$marker" || true)"
    if [[ "$matches" != "0" ]]; then
        echo "error: the swap reasons stage found in Release binary ($marker, $matches references)" >&2
        exit 1
    fi
done
echo "Release bundle is clean: no demo data, no closet import."
