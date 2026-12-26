#!/usr/bin/env bash
# tests/parity.sh — the GDScript camera math (addons/godot_clay/cam_math.gd, cam_follow.gd) against CozyClay itself.
# License: AGPL-3.0-or-later (godot_clay).
# CozyClay's modules are imported read-only in Node, the same inputs run through Godot (headless: no GPU), and every
# pos / yaw / pitch / fov value must agree within 1e-4. Exit 0 = PARITY OK.
# Needs: node, the cozyclay npm package (npm install -g cozyclay, or COZYCLAY=<package folder>), GODOT=<Godot 4 binary>.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd -W 2>/dev/null || pwd)"
# shellcheck disable=SC1091
[ -f .clay.env ] && . ./.clay.env
G="${GODOT:-godot}"
export COZYCLAY="${COZYCLAY:-$(npm root -g 2>/dev/null)/cozyclay}"
mkdir -p out/test
[ -f out/.gdignore ] || : > out/.gdignore
node tests/parity.mjs make "$ROOT/out/test/parity_cases.json"
timeout 60 "$G" --headless --path . -s res://tests/parity.gd -- in="$ROOT/out/test/parity_cases.json" out="$ROOT/out/test/parity_godot.json" 2>&1 | grep -a "parity\]\|ERROR\|error" || true
node tests/parity.mjs check "$ROOT/out/test/parity_cases.json" "$ROOT/out/test/parity_godot.json"
