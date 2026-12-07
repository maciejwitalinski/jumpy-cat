#!/usr/bin/env bash
# Desktop build: indie mode by default - no lives, no debug tools, no interstitials (the DummyAds backend
# stands in for the ad placements you opt into).
#   tools/run_desktop.sh [game flags...]
# Game flags: --lives (enable lives: respawn / revive)  --debug (debug tools: stage jumps, skull)
#             --infinite-shield (needs --debug)  --interstitials  --ad=ok|fail|nofill  --touch (phone UI)
set -euo pipefail
cd "$(dirname "$0")/.."
exec tools/godot --path . -- --platform=desktop "$@"
