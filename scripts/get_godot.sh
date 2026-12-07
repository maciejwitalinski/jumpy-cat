#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V="${GODOT_VERSION:-4.3-stable}"
BIN="tools/Godot_v${V}_linux.x86_64"
if [ -x "$BIN" ]; then
  echo "already present: $BIN"
else
  mkdir -p tools
  URL="https://github.com/godotengine/godot/releases/download/${V}/Godot_v${V}_linux.x86_64.zip"
  curl -fL --retry 3 -o "tools/godot.zip" "$URL"
  unzip -o -d tools tools/godot.zip >/dev/null
  rm -f tools/godot.zip
  chmod +x "$BIN"
  ln -sf "Godot_v${V}_linux.x86_64" tools/godot
fi
tools/godot --headless --version
