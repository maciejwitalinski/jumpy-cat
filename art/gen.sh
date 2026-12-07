#!/usr/bin/env bash
# Generate art assets via SwarmUI (local ComfyUI backend, model: qwen_image_2.1).
# Local Qwen agent: do not run this (VRAM). Cloud agent: SwarmUI is up, run freely.
# Prereq: ./launch-linux.sh in /mnt/data/apps/SwarmUI (default http://localhost:7801).
# Env overrides: SWARM_URL, MODEL_MATCH, SEED (42; -1 = random per asset), STEPS (30), NEG_PROMPT.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p art/raw
python3 art/swarm_gen.py art/prompts.tsv art/raw
