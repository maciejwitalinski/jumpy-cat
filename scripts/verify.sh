#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Launch check: import assets/class registry, then boot the project headless for 90 frames; any load/script error => non-zero exit.
status=0
out=$(tools/godot --headless --path . --import 2>&1) || status=1
printf '%s\n' "$out"
if grep -Eq 'SCRIPT ERROR|Failed to load script' <<<"$out"; then status=1; fi
out=$(tools/godot --headless --path . --quit-after 90 2>&1) || status=1
printf '%s\n' "$out"
if grep -Eq 'SCRIPT ERROR|Failed to load script' <<<"$out"; then status=1; fi
exit $status
